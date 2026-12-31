/// При отдельном праве записи в журнал доступен только замер смены.
/// Полный режим также включает настройки, дооснащение и качество данных.
/// 1) «Замер смены» — ручной ввод T/P/G для котельных без контроллеров;
/// 2) «Уставки» — выбор температурного графика (95/70, 105/70, 115/70), порогов давления/подпитки/КПД;
/// 3) «Контроллеры» — выпуск `X-Telemetry-Key` для ОВЕН / ЛЭРС / JSON API + готовый пример интеграции;
/// 4) «Схема 2.5D/3D» — переключение авто-мнемосхемы и кастомной 3D-подложки.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../database/offline_identity.dart';
import '../../../models/telemetry_models.dart';
import '../../../services/permission_service.dart';
import '../../../services/tenant_service.dart';
import '../../../providers/boiler_digital_twin_provider.dart';
import '../../../services/telemetry_service.dart';
import '../../../services/equipment_service.dart';
import '../../../utils/realtime_screen_mixin.dart';
import '../../live_conflict_guard.dart';
import '../../../utils/app_theme.dart';
import '../../ios_ui.dart';

Future<void> showTelemetrySettingsSheet(
  BuildContext context, {
  required int boilerHouseId,
  required BoilerDigitalTwinModel twin,
  int initialTab = 0,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 720),
    builder: (_) => TelemetrySettingsSheet(
      boilerHouseId: boilerHouseId,
      twin: twin,
      initialTab: initialTab,
    ),
  );
}

class TelemetrySettingsSheet extends ConsumerStatefulWidget {
  final int boilerHouseId;
  final BoilerDigitalTwinModel twin;
  final int initialTab;

  const TelemetrySettingsSheet({
    super.key,
    required this.boilerHouseId,
    required this.twin,
    this.initialTab = 0,
  });

  @override
  ConsumerState<TelemetrySettingsSheet> createState() => _TelemetrySettingsSheetState();
}

class _TelemetrySettingsSheetState extends ConsumerState<TelemetrySettingsSheet> {
  late final int _session;
  late final OfflineIdentity _owner;

  @override
  void initState() {
    super.initState();
    _session = TenantService.sessionGeneration;
    _owner = ref.read(offlineIdentityProvider);
  }

  bool _current() => mounted && _session == TenantService.sessionGeneration &&
      _owner == ref.read(offlineIdentityProvider);

  @override
  Widget build(BuildContext context) {
    final rights = ref.watch(permissionStateProvider);
    if (ref.watch(tenantSessionProvider) != _session ||
        ref.watch(offlineIdentityProvider) != _owner || !rights.canSubmitManualMeasurement) {
      return const Material(child: SafeArea(child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('Нет доступа к замеру смены'),
      )));
    }
    // При отзыве настройки удаляем весь прежний редактор вместе с
    // подписками, черновиками и данными контроллеров.
    final manualOnly = !rights.canRunBoilerSimulation;
    return _TelemetryEditor(
      key: ValueKey(manualOnly),
      boilerHouseId: widget.boilerHouseId,
      twin: widget.twin,
      initialTab: widget.initialTab,
      manualOnly: manualOnly,
      current: _current,
    );
  }
}

class _TelemetryEditor extends ConsumerStatefulWidget {
  final int boilerHouseId;
  final BoilerDigitalTwinModel twin;
  final int initialTab;
  final bool manualOnly;
  final bool Function() current;

  const _TelemetryEditor({
    super.key,
    required this.boilerHouseId,
    required this.twin,
    required this.initialTab,
    required this.manualOnly,
    required this.current,
  });

  @override
  ConsumerState<_TelemetryEditor> createState() => _TelemetryEditorState();
}

class _TelemetryEditorState extends ConsumerState<_TelemetryEditor>
    with SingleTickerProviderStateMixin, RealtimeScreenMixin<_TelemetryEditor> {
  bool get _canConfigure => mounted && widget.current() && !widget.manualOnly &&
      ref.read(permissionStateProvider).canRunBoilerSimulation;

  bool get _canMeasure => mounted && widget.current() &&
      ref.read(permissionStateProvider).canSubmitManualMeasurement;

  late final LiveConflictController _settings;
  int _devicesRequest = 0;
  int _qualityRequest = 0;
  int _commissioningRequest = 0;
  late final TabController _tabs;

  // Вкладка 1: Замер смены
  late final TextEditingController _tSupCtrl;
  late final TextEditingController _pSupCtrl;
  late final TextEditingController _gSupCtrl;
  late final TextEditingController _tRetCtrl;
  late final TextEditingController _pRetCtrl;
  late final TextEditingController _gRetCtrl;
  late final TextEditingController _pGasCtrl;
  late final TextEditingController _gGasCtrl;
  late final TextEditingController _tOutCtrl;

  // Вкладка 2: Уставки и график
  late String _curveCode;
  late String _pressureUnit;
  late final TextEditingController _minGasCtrl;
  late final TextEditingController _maxMakeupCtrl;
  late final TextEditingController _targetEffCtrl;
  late final TextEditingController _tempDevCtrl;
  late final TextEditingController _offlineSecCtrl;
  late final TextEditingController _escalationMinCtrl;
  late final TextEditingController _autoIncidentMinCtrl;
  late Set<String> _escalationRoles;
  late bool _autoIncident;
  late bool _pushOnAlarm;
  late bool _pushOnCritical;

  // Вкладка 3: Контроллеры
  List<BoilerTelemetryDeviceModel> _devices = const [];
  bool _loadingDevices = true;
  String? _newlyCreatedKey;
  late final _devNameCtrl = TextEditingController(text: 'Шкаф ОВЕН ПЛК210');
  String _devProfile = 'owen_cloud';

  // Вкладка 4: Режим схемы
  late String _visualMode;
  late final TextEditingController _customUrlCtrl;

  // Вкладка 5: Дооснащение (4 этапа)
  BoilerTelemetryCommissioningModel? _commissioning;
  int _commStage = 1;
  List<CommissioningPointModel> _commPoints = const [];
  late final _commNotesCtrl = TextEditingController();
  bool _loadingComm = true;

  // Вкладка 6: Качество данных (Data Quality)
  TelemetryDataQualityModel? _dataQuality;
  bool _loadingDq = true;
  bool _sendingTestPacket = false;

  bool _saving = false;
  bool _tabsCanScrollLeft = false;
  bool _tabsCanScrollRight = false;
  bool _pendingTabsLeft = false;
  bool _pendingTabsRight = false;
  bool _tabHintUpdateScheduled = false;

  @override
  void initState() {
    super.initState();
    final l = widget.twin.latest;

    _tSupCtrl = TextEditingController(text: l?.supplyTempC?.toStringAsFixed(1) ?? '65.0');
    _pSupCtrl = TextEditingController(text: l?.supplyPressureKgf?.toStringAsFixed(2) ?? '6.20');
    _gSupCtrl = TextEditingController(text: l?.supplyFlowTH?.toStringAsFixed(1) ?? '230.0');
    _tRetCtrl = TextEditingController(text: l?.returnTempC?.toStringAsFixed(1) ?? '50.0');
    _pRetCtrl = TextEditingController(text: l?.returnPressureKgf?.toStringAsFixed(2) ?? '4.80');
    _gRetCtrl = TextEditingController(text: l?.returnFlowTH?.toStringAsFixed(1) ?? '228.5');
    _pGasCtrl = TextEditingController(text: l?.gasPressureKgf?.toStringAsFixed(2) ?? '1.85');
    _gGasCtrl = TextEditingController(text: l?.gasFlowM3H?.toStringAsFixed(1) ?? '335.0');
    _tOutCtrl = TextEditingController(text: l?.outdoorTempC?.toStringAsFixed(1) ?? '5.0');

    if (widget.manualOnly) return;
    _tabs = TabController(length: 6, vsync: this, initialIndex: widget.initialTab.clamp(0, 5));
    final c = widget.twin.config;
    _curveCode = c.tempCurveCode;
    _pressureUnit = c.pressureUnit;
    _minGasCtrl = TextEditingController(text: c.minGasPressureKgf.toStringAsFixed(2));
    _maxMakeupCtrl = TextEditingController(text: c.maxMakeupFlowTH.toStringAsFixed(1));
    _targetEffCtrl = TextEditingController(text: c.targetEfficiencyPct.toStringAsFixed(0));
    _tempDevCtrl = TextEditingController(text: c.tempDeviationWarnC.toStringAsFixed(1));
    _offlineSecCtrl = TextEditingController(text: c.offlineTimeoutSeconds.toString());
    _escalationMinCtrl =
        TextEditingController(text: (c.escalationDelaySec / 60.0).round().clamp(1, 120).toString());
    _autoIncidentMinCtrl = TextEditingController(
        text: (c.autoCreateIncidentDelaySec / 60.0).round().clamp(1, 120).toString());
    _escalationRoles = c.escalationRoleIds.isNotEmpty
        ? c.escalationRoleIds.map((r) => r == 'MANAGER' ? 'SITE_MANAGER' : r).toSet()
        : <String>{'ADMIN', 'SITE_MANAGER'};
    _autoIncident = c.autoCreateIncident;
    _pushOnAlarm = c.pushOnAlarm;
    _pushOnCritical = c.pushOnCritical;

    _visualMode = c.twinVisualMode;
    _customUrlCtrl = TextEditingController(text: c.customSchematicUrl ?? '');

    _settings = LiveConflictController(
      entityType: 'telemetry_config',
      initialVersion: c.updatedAt,
      entityId: widget.boilerHouseId,
      detectChanges: true,
      readCurrentValues: _readDraft,
      onCleanPatch: _applyPatch,
    )..addListener(() { if (mounted) setState(() {}); });
    _settings.resetDirty();
    if (!_canConfigure) return;
    ref.listenManual(boilerDigitalTwinProvider(widget.boilerHouseId).select(
      (state) => state.twin?.config,
    ), (previous, next) {
      if (mounted && next != null) _settings.applySnapshot(_readConfig(next), version: next.updatedAt);
    });
    subscribeRealtime(
      const {'telemetry_device', 'telemetry_commissioning', 'telemetry_config'},
      where: (event) => affectsBoilerHouse(event, widget.boilerHouseId),
      readsFromServer: true,
      onEvents: (events) {
        if (events.any((e) => e.matchesEntity('telemetry_device'))) _loadDevices();
        if (events.any((e) => e.matchesEntity('telemetry_commissioning'))) _loadCommissioning();
        _loadDataQuality();
      },
    );
    _loadDevices();
    _loadCommissioning();
    _loadDataQuality();
  }

  Map<String, TextEditingController> get _settingsEditors => {
    'min_gas_pressure_kgf': _minGasCtrl,
    'max_makeup_flow_t_h': _maxMakeupCtrl,
    'target_efficiency_pct': _targetEffCtrl,
    'temp_deviation_warn_c': _tempDevCtrl,
    'offline_timeout_seconds': _offlineSecCtrl,
    'escalation_minutes': _escalationMinCtrl,
    'auto_incident_minutes': _autoIncidentMinCtrl,
    'custom_schematic_url': _customUrlCtrl,
    'hardware_spec_notes': _commNotesCtrl,
  };

  Map<String, dynamic> _readDraft() => {
    for (final e in _settingsEditors.entries) e.key: e.value.text.trim(),
    'temp_curve_code': _curveCode,
    'pressure_unit': _pressureUnit,
    'escalation_role_ids': _escalationRoles.toList()..sort(),
    'auto_create_incident': _autoIncident,
    'push_on_alarm': _pushOnAlarm,
    'push_on_critical': _pushOnCritical,
    'twin_visual_mode': _visualMode,
    'current_stage': _commStage,
    'points': [for (final p in _commPoints) p.toJson()],
  };

  Map<String, dynamic> _readConfig(BoilerTelemetryConfigModel config) => {
    'temp_curve_code': config.tempCurveCode,
    'pressure_unit': config.pressureUnit,
    'min_gas_pressure_kgf': config.minGasPressureKgf.toStringAsFixed(2),
    'max_makeup_flow_t_h': config.maxMakeupFlowTH.toStringAsFixed(1),
    'target_efficiency_pct': config.targetEfficiencyPct.toStringAsFixed(0),
    'temp_deviation_warn_c': config.tempDeviationWarnC.toStringAsFixed(1),
    'offline_timeout_seconds': config.offlineTimeoutSeconds.toString(),
    'escalation_minutes': (config.escalationDelaySec / 60).round().clamp(1, 120).toString(),
    'auto_incident_minutes': (config.autoCreateIncidentDelaySec / 60).round().clamp(1, 120).toString(),
    'escalation_role_ids': config.escalationRoleIds.isEmpty ? ['ADMIN', 'SITE_MANAGER']
        : (config.escalationRoleIds.map((r) => r == 'MANAGER' ? 'SITE_MANAGER' : r).toSet().toList()..sort()),
    'auto_create_incident': config.autoCreateIncident,
    'push_on_alarm': config.pushOnAlarm,
    'push_on_critical': config.pushOnCritical,
    'twin_visual_mode': config.twinVisualMode,
    'custom_schematic_url': config.customSchematicUrl ?? '',
  };

  void _applyPatch(Map<String, dynamic> fields) {
    for (final e in _settingsEditors.entries) {
      if (fields.containsKey(e.key)) e.value.text = fields[e.key].toString();
    }
    _curveCode = fields['temp_curve_code'] ?? _curveCode;
    _pressureUnit = fields['pressure_unit'] ?? _pressureUnit;
    _autoIncident = fields['auto_create_incident'] ?? _autoIncident;
    _pushOnAlarm = fields['push_on_alarm'] ?? _pushOnAlarm;
    _pushOnCritical = fields['push_on_critical'] ?? _pushOnCritical;
    _visualMode = fields['twin_visual_mode'] ?? _visualMode;
    _commStage = fields['current_stage'] ?? _commStage;
    if (fields.containsKey('escalation_role_ids')) {
      _escalationRoles = (fields['escalation_role_ids'] as List).cast<String>().toSet();
    }
    if (fields.containsKey('points')) {
      _commPoints = (fields['points'] as List).cast<Map<String, dynamic>>()
          .map(CommissioningPointModel.fromJson).toList();
    }
  }

  void _applyCommissioning(BoilerTelemetryCommissioningModel model) {
    _commissioning = model;
    _settings.applySnapshot({
      'current_stage': model.currentStage,
      'points': [for (final point in model.points) point.toJson()],
      'hardware_spec_notes': model.hardwareSpecNotes ?? '',
    });
  }

  @override
  void dispose() {
    if (!widget.manualOnly) {
      _settings.dispose();
      _tabs.dispose();
    }
    for (final ctrl in [
      _tSupCtrl,
      _pSupCtrl,
      _gSupCtrl,
      _tRetCtrl,
      _pRetCtrl,
      _gRetCtrl,
      _pGasCtrl,
      _gGasCtrl,
      _tOutCtrl,
      if (!widget.manualOnly) ...[
        _minGasCtrl,
        _maxMakeupCtrl,
        _targetEffCtrl,
        _tempDevCtrl,
        _offlineSecCtrl,
        _escalationMinCtrl,
        _autoIncidentMinCtrl,
        _devNameCtrl,
        _customUrlCtrl,
        _commNotesCtrl,
      ],
    ]) {
      ctrl.dispose();
    }
    super.dispose();
  }

  double? _parseNum(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<void> _loadDevices() async {
    if (!_canConfigure) return;
    final request = ++_devicesRequest;
    try {
      final list = await ref
          .read(telemetryServiceProvider)
          .fetchDevices(widget.boilerHouseId);
      if (mounted && request == _devicesRequest) {
        setState(() {
          _devices = list;
          _loadingDevices = false;
        });
      }
    } catch (_) {
      if (mounted && request == _devicesRequest) setState(() => _loadingDevices = false);
    }
  }

  Future<void> _saveManual() async {
    if (!_canMeasure || _saving) return;
    setState(() => _saving = true);
    final ok = await ref
        .read(boilerDigitalTwinProvider(widget.boilerHouseId).notifier)
        .submitManualMeasurement({
      if (_parseNum(_tSupCtrl) != null) 'supply_temp_c': _parseNum(_tSupCtrl),
      if (_parseNum(_pSupCtrl) != null) 'supply_pressure_kgf': _parseNum(_pSupCtrl),
      if (_parseNum(_gSupCtrl) != null) 'supply_flow_t_h': _parseNum(_gSupCtrl),
      if (_parseNum(_tRetCtrl) != null) 'return_temp_c': _parseNum(_tRetCtrl),
      if (_parseNum(_pRetCtrl) != null) 'return_pressure_kgf': _parseNum(_pRetCtrl),
      if (_parseNum(_gRetCtrl) != null) 'return_flow_t_h': _parseNum(_gRetCtrl),
      if (_parseNum(_pGasCtrl) != null) 'gas_pressure_kgf': _parseNum(_pGasCtrl),
      if (_parseNum(_gGasCtrl) != null) 'gas_flow_m3_h': _parseNum(_gGasCtrl),
      if (_parseNum(_tOutCtrl) != null) 'outdoor_temp_c': _parseNum(_tOutCtrl),
    });
    if (mounted) {
      setState(() => _saving = false);
      if (ok && _canMeasure) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Замер смены сохранён и обновлён на схеме')),
        );
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _saveThresholds() async {
    if (!_canConfigure) return;
    setState(() => _saving = true);
    final ok = await ref
        .read(boilerDigitalTwinProvider(widget.boilerHouseId).notifier)
        .updateConfig({
      'temp_curve_code': _curveCode,
      'pressure_unit': _pressureUnit,
      if (_parseNum(_minGasCtrl) != null) 'min_gas_pressure_kgf': _parseNum(_minGasCtrl),
      if (_parseNum(_maxMakeupCtrl) != null) 'max_makeup_flow_t_h': _parseNum(_maxMakeupCtrl),
      if (_parseNum(_targetEffCtrl) != null) 'target_efficiency_pct': _parseNum(_targetEffCtrl),
      if (_parseNum(_tempDevCtrl) != null) 'temp_deviation_warn_c': _parseNum(_tempDevCtrl),
      if (_parseNum(_offlineSecCtrl) != null)
        'offline_timeout_seconds': _parseNum(_offlineSecCtrl)!.round().clamp(15, 3600),
      if (_parseNum(_escalationMinCtrl) != null)
        'escalation_delay_sec': ((_parseNum(_escalationMinCtrl)! * 60).round()).clamp(30, 7200),
      if (_parseNum(_autoIncidentMinCtrl) != null)
        'auto_create_incident_delay_sec':
            ((_parseNum(_autoIncidentMinCtrl)! * 60).round()).clamp(30, 7200),
      'escalation_role_ids': _escalationRoles.toList(),
      'auto_create_incident': _autoIncident,
      'push_on_alarm': _pushOnAlarm,
      'push_on_critical': _pushOnCritical,
    }, ifUnmodifiedSince: _settings.baseVersion);
    if (mounted) {
      setState(() => _saving = false);
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Уставки и температурный график сохранены')),
        );
      }
    }
  }

  Future<void> _saveVisualMode() async {
    if (!_canConfigure) return;
    setState(() => _saving = true);
    final ok = await ref
        .read(boilerDigitalTwinProvider(widget.boilerHouseId).notifier)
        .updateConfig({
      'twin_visual_mode': _visualMode,
      'custom_schematic_url': _customUrlCtrl.text.trim().isEmpty ? null : _customUrlCtrl.text.trim(),
    }, ifUnmodifiedSince: _settings.baseVersion);
    if (mounted) {
      setState(() => _saving = false);
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Режим визуализации сохранён')),
        );
      }
    }
  }

  Future<void> _createDevice() async {
    if (!_canConfigure) return;
    final name = _devNameCtrl.text.trim();
    if (name.length < 2) return;
    setState(() => _saving = true);
    try {
      final created = await ref.read(telemetryServiceProvider).createDevice(
            widget.boilerHouseId,
            name: name,
            protocolProfile: _devProfile,
          );
      if (mounted) {
        setState(() {
          _newlyCreatedKey = created.plainApiKey;
          _saving = false;
        });
        await _loadDevices();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка создания контроллера: $e')),
        );
      }
    }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final onSurface = cs.onSurface;
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final media = MediaQuery.of(context);
    final isNarrow = media.size.width < 380;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final secondaryInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final tabActiveInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final dividerInk =
        isDark ? const Color(0xFF2D364A) : const Color(0xFFCBD5E1);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;
    final baseTitle = theme.textTheme.titleMedium ?? baseLabel;

    final addressSubtitle = widget.twin.boilerHouseAddress.isNotEmpty
        ? widget.twin.boilerHouseAddress
        : 'Котельная #${widget.boilerHouseId}';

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
              width: 48,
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
      key: ValueKey(widget.manualOnly ? 'telemetry_manual_sheet' : 'telemetry_settings_sheet'),
      height: media.size.height * 0.84,
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppTheme.sheetCornerRadius),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: onSurface.withAlpha(70),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 12 : 16,
                4,
                isNarrow ? 10 : 12,
                10,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: IosSquircleIcon(
                      icon: widget.manualOnly ? Icons.edit_note_rounded : Icons.tune_rounded,
                      color: accent,
                      size: isNarrow ? 34 : 36,
                    ),
                  ),
                  SizedBox(width: isNarrow ? 10 : 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.manualOnly ? 'Замер смены' : 'Настройки телеметрии и схемы',
                          softWrap: true,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: baseTitle.copyWith(
                            fontSize: isNarrow ? 16 : 17,
                            fontWeight: FontWeight.w700,
                            height: 1.22,
                            letterSpacing: -0.25,
                            color: titleInk,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          addressSubtitle,
                          softWrap: true,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: baseBodySmall.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                            color: secondaryInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  IosCircleIconButton(
                    icon: Icons.close_rounded,
                    tooltip: 'Закрыть',
                    size: 32,
                    iconSize: 18,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Divider(height: 1, thickness: 0.75, color: dividerInk),
            if (widget.manualOnly)
              Expanded(child: _buildManualTab(accent))
            else ...[
              LiveConflictBanner(
                controller: _settings,
                entityLabel: 'Настройки телеметрии',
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
                        controller: _tabs,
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
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        unselectedLabelStyle: baseLabel.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        tabs: const [
                          Tab(text: 'Замер смены'),
                          Tab(text: 'Уставки и график'),
                          Tab(text: 'Контроллеры (API)'),
                          Tab(text: 'Схема 2.5D/3D'),
                          Tab(text: 'Дооснащение (4 этапа)'),
                          Tab(text: 'Качество данных'),
                        ],
                      ),
                      if (_tabsCanScrollLeft) buildTabScrollHint(isRight: false),
                      if (_tabsCanScrollRight) buildTabScrollHint(isRight: true),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, thickness: 0.75, color: dividerInk),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _buildManualTab(accent),
                    _buildThresholdsTab(accent),
                    _buildDevicesTab(accent, onSurface),
                    _buildVisualTab(accent, onSurface),
                    _buildCommissioningTab(accent, onSurface),
                    _buildDataQualityTab(accent, onSurface),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildManualTab(Color accent) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final singleColumn = screenWidth < 460 * textScale;
    final hPad = isNarrow ? 12.0 : 16.0;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final focusBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    Widget sectionHeading(String title) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          title.toUpperCase(),
          softWrap: true,
          style: baseBodySmall.copyWith(
            color: labelInk,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.55,
            height: 1.25,
          ),
        ),
      );
    }

    Widget manualNumField(
      TextEditingController ctrl,
      String label,
      String unit,
    ) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label ($unit)',
            softWrap: true,
            style: baseBodySmall.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: labelInk,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            style: baseBody.copyWith(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: titleInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: fieldFill,
              contentPadding: EdgeInsets.symmetric(
                horizontal: isNarrow ? 10 : 12,
                vertical: isNarrow ? 10 : 11,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: fieldBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: fieldBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: focusBorder, width: 1.5),
              ),
            ),
          ),
        ],
      );
    }

    Widget fieldPair(Widget left, Widget right) {
      if (singleColumn) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            left,
            const SizedBox(height: 10),
            right,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: left),
          const SizedBox(width: 10),
          Expanded(child: right),
        ],
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        hPad,
        14,
        hPad,
        18 + media.padding.bottom,
      ),
      children: [
        sectionHeading('Подача и обратка'),
        IosGlassCard(
          padding: EdgeInsets.all(isNarrow ? 11 : 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              fieldPair(
                manualNumField(_tSupCtrl, 'T подачи', '°C'),
                manualNumField(_tRetCtrl, 'T обратки', '°C'),
              ),
              const SizedBox(height: 10),
              fieldPair(
                manualNumField(_pSupCtrl, 'P подачи', 'кгс/см²'),
                manualNumField(_pRetCtrl, 'P обратки', 'кгс/см²'),
              ),
              const SizedBox(height: 10),
              fieldPair(
                manualNumField(_gSupCtrl, 'G подачи', 'т/ч'),
                manualNumField(_gRetCtrl, 'G обратки', 'т/ч'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        sectionHeading('Газ и погода'),
        IosGlassCard(
          padding: EdgeInsets.all(isNarrow ? 11 : 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              fieldPair(
                manualNumField(_pGasCtrl, 'P газа', 'кгс/см²'),
                manualNumField(_gGasCtrl, 'Расход газа', 'м³/ч'),
              ),
              const SizedBox(height: 10),
              manualNumField(_tOutCtrl, 'Наружная температура', '°C'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: primaryBtnBg,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: baseLabel.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            onPressed: _saving ? null : _saveManual,
            icon: const Icon(Icons.check_rounded),
            label: const Text(
              'Сохранить замер смены',
              softWrap: true,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildThresholdsTab(Color accent) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final singleColumn = screenWidth < 460 * textScale;
    final hPad = isNarrow ? 12.0 : 16.0;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final focusBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final dividerInk =
        isDark ? const Color(0xFF2D364A) : const Color(0xFFE2E8F0);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    Widget sectionHeading(String title) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          title.toUpperCase(),
          softWrap: true,
          style: baseBodySmall.copyWith(
            color: labelInk,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.55,
            height: 1.25,
          ),
        ),
      );
    }

    Widget subLabel(String text) {
      return Text(
        text,
        softWrap: true,
        style: baseBodySmall.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          height: 1.25,
          color: labelInk,
        ),
      );
    }

    Widget thresholdNumField(
      TextEditingController ctrl,
      String label,
      String unit,
    ) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label ($unit)',
            softWrap: true,
            style: baseBodySmall.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: labelInk,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            style: baseBody.copyWith(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: titleInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: fieldFill,
              contentPadding: EdgeInsets.symmetric(
                horizontal: isNarrow ? 10 : 12,
                vertical: isNarrow ? 10 : 11,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: fieldBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: fieldBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: focusBorder, width: 1.5),
              ),
            ),
          ),
        ],
      );
    }

    Widget fieldPair(Widget left, Widget right) {
      if (singleColumn) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            left,
            const SizedBox(height: 10),
            right,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: left),
          const SizedBox(width: 10),
          Expanded(child: right),
        ],
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        hPad,
        14,
        hPad,
        18 + media.padding.bottom,
      ),
      children: [
        sectionHeading('Температурный график и единицы'),
        IosGlassCard(
          padding: EdgeInsets.all(isNarrow ? 11 : 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              subLabel('График подачи / обратки (°C)'),
              const SizedBox(height: 6),
              IosSegmentedControl<String>(
                segments: const {
                  '95_70': '95 / 70',
                  '105_70': '105 / 70',
                  '115_70': '115 / 70',
                },
                selected: const {'95_70', '105_70', '115_70'}.contains(_curveCode)
                    ? _curveCode
                    : '95_70',
                unselectedTextColor: labelInk,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _curveCode = v);
                },
              ),
              const SizedBox(height: 12),
              subLabel('Единицы отображения давления'),
              const SizedBox(height: 6),
              IosSegmentedControl<String>(
                key: const ValueKey('settings_pressure_unit_dropdown'),
                segments: const {
                  'kgf': 'кгс/см²',
                  'bar': 'бар',
                  'mpa': 'МПа',
                },
                selected: const {'kgf', 'bar', 'mpa'}.contains(_pressureUnit)
                    ? _pressureUnit
                    : 'kgf',
                unselectedTextColor: labelInk,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _pressureUnit = v);
                },
              ),
              const SizedBox(height: 12),
              fieldPair(
                thresholdNumField(_tempDevCtrl, 'Допуск T подачи', '±°C'),
                thresholdNumField(_targetEffCtrl, 'Целевой КПД', '%'),
              ),
              const SizedBox(height: 10),
              fieldPair(
                thresholdNumField(_maxMakeupCtrl, 'Макс. подпитка', 'т/ч'),
                thresholdNumField(_minGasCtrl, 'Мин. давление газа', 'кгс/см²'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        sectionHeading('Оповещения, SLA-эскалация и автоинциденты'),
        IosGlassCard(
          padding: EdgeInsets.all(isNarrow ? 11 : 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              fieldPair(
                thresholdNumField(_escalationMinCtrl, 'SLA-эскалация', 'мин'),
                thresholdNumField(_offlineSecCtrl, 'Таймаут офлайн', 'сек'),
              ),
              const SizedBox(height: 12),
              subLabel('Кому отправлять SLA-эскалацию (роли):'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in const [
                    ('SITE_MANAGER', 'Начальник участка'),
                    ('ADMIN', 'Администратор'),
                    ('DISPATCHER', 'Диспетчер'),
                  ])
                    Builder(
                      builder: (_) {
                        final selected = _escalationRoles.contains(r.$1);
                        return Semantics(
                          button: true,
                          selected: selected,
                          child: GestureDetector(
                            key: ValueKey('settings_esc_role_${r.$1}'),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                if (_escalationRoles.contains(r.$1)) {
                                  _escalationRoles.remove(r.$1);
                                } else {
                                  _escalationRoles.add(r.$1);
                                }
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: selected ? primaryBtnBg : fieldFill,
                                borderRadius: BorderRadius.circular(
                                  AppTheme.pillCornerRadius,
                                ),
                                border: Border.all(
                                  color: selected ? primaryBtnBg : fieldBorder,
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (selected) ...[
                                    const Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                  Flexible(
                                    child: Text(
                                      r.$2,
                                      softWrap: true,
                                      style: baseLabel.copyWith(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.2,
                                        color: selected
                                            ? Colors.white
                                            : titleInk,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: dividerInk),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  'Push при Аварии (останов котла / давление / утечка)',
                  softWrap: true,
                  style: baseLabel.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: titleInk,
                  ),
                ),
                value: _pushOnAlarm,
                onChanged: (v) => setState(() => _pushOnAlarm = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  'Push при Критической (загазованность / обесточивание)',
                  softWrap: true,
                  style: baseLabel.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: titleInk,
                  ),
                ),
                value: _pushOnCritical,
                onChanged: (v) => setState(() => _pushOnCritical = v),
              ),
              Divider(height: 1, color: dividerInk),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Автосоздание инцидента при длительной аварии',
                  softWrap: true,
                  style: baseLabel.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: titleInk,
                  ),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'По умолчанию показывается рекомендация и кнопка «Создать инцидент в 1 тап»',
                    softWrap: true,
                    style: baseBodySmall.copyWith(
                      fontSize: 12,
                      height: 1.3,
                      color: labelInk,
                    ),
                  ),
                ),
                value: _autoIncident,
                onChanged: (v) => setState(() => _autoIncident = v),
              ),
              if (_autoIncident) ...[
                const SizedBox(height: 8),
                thresholdNumField(
                  _autoIncidentMinCtrl,
                  'Задержка автосоздания инцидента',
                  'мин',
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: primaryBtnBg,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: baseLabel.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            onPressed: _saving || _settings.hasWarning ? null : _saveThresholds,
            icon: const Icon(Icons.save_rounded),
            label: const Text(
              'Сохранить уставки',
              softWrap: true,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDevicesTab(Color accent, Color onSurface) {
    final ingestUrl = ref.read(telemetryServiceProvider).ingestEndpointAbsoluteUrl;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final isNarrow = screenWidth < 380;
    final hPad = isNarrow ? 12.0 : 16.0;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final focusBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final dividerInk =
        isDark ? const Color(0xFF2D364A) : const Color(0xFFE2E8F0);
    final dangerInk =
        isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B);
    final dangerBg =
        isDark ? const Color(0xFF3B151D) : const Color(0xFFFEE2E2);
    final dangerBorder =
        isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final revokeIconInk =
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final fieldTextStyle = baseBody.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: titleInk,
    );
    final btnTextStyle = baseLabel.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      height: 1.25,
      color: Colors.white,
    );

    const profileItems = <(String, String)>[
      ('owen_cloud', 'ОВЕН / OwenCloud (теги T1/T2/P1/P2/G1/Pg)'),
      ('lers', 'ЛЭРС УЧЁТ / ВКТ-7 (t1/t2/p1/m1/q)'),
      ('json_standard', 'Универсальный JSON API (MQTT/Modbus-bridge)'),
    ];

    Widget sectionHeading(String title) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          title.toUpperCase(),
          softWrap: true,
          style: baseBodySmall.copyWith(
            color: labelInk,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.55,
            height: 1.25,
          ),
        ),
      );
    }

    Widget fieldLabel(String text) {
      return Text(
        text,
        softWrap: true,
        style: baseBodySmall.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          height: 1.25,
          color: labelInk,
        ),
      );
    }

    InputDecoration fieldDecoration({EdgeInsetsGeometry? contentPadding}) {
      return InputDecoration(
        isDense: true,
        filled: true,
        fillColor: fieldFill,
        contentPadding: contentPadding ??
            EdgeInsets.symmetric(
              horizontal: isNarrow ? 10 : 12,
              vertical: isNarrow ? 10 : 11,
            ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: fieldBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: fieldBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: focusBorder, width: 1.5),
        ),
      );
    }

    Widget buildRevokedBadge() {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: dangerBg,
          borderRadius: BorderRadius.circular(AppTheme.pillCornerRadius),
          border: Border.all(color: dangerBorder, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.block_rounded,
              size: 13,
              color: dangerInk,
            ),
            const SizedBox(width: 4),
            Text(
              'отозван',
              style: baseLabel.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.2,
                color: dangerInk,
              ),
            ),
          ],
        ),
      );
    }

    Widget buildDeviceRow(BoilerTelemetryDeviceModel d) {
      final metadata = Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: fieldFill,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: dividerInk),
            ),
            child: Text(
              d.protocolProfile,
              softWrap: true,
              style: baseBodySmall.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.25,
                color: labelInk,
              ),
            ),
          ),
          if (d.apiKeyPrefix.isNotEmpty)
            Text(
              '${d.apiKeyPrefix}…',
              softWrap: true,
              style: baseBodySmall.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                height: 1.25,
                color: labelInk,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          Text(
            'пакетов: ${d.packetsReceived}',
            softWrap: true,
            style: baseBodySmall.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: labelInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );

      final revokeButton = d.isActive
          ? IconButton(
              tooltip: 'Отозвать ключ',
              style: IconButton.styleFrom(
                backgroundColor: dangerBg,
                foregroundColor: revokeIconInk,
                minimumSize: const Size(40, 40),
                padding: const EdgeInsets.all(8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: dangerBorder.withAlpha(isDark ? 120 : 90)),
                ),
              ),
              icon: Icon(Icons.block_rounded, color: revokeIconInk, size: 19),
              onPressed: () async {
                if (!_canConfigure) return;
                await ref
                    .read(telemetryServiceProvider)
                    .revokeDevice(widget.boilerHouseId, d.id);
                await _loadDevices();
              },
            )
          : null;

      return Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 12 : 16,
          vertical: 11,
        ),
        child: isNarrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          d.name,
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                            color: titleInk,
                          ),
                        ),
                      ),
                      if (revokeButton != null) ...[
                        const SizedBox(width: 8),
                        revokeButton,
                      ],
                    ],
                  ),
                  if (!d.isActive) ...[
                    const SizedBox(height: 6),
                    buildRevokedBadge(),
                  ],
                  const SizedBox(height: 6),
                  metadata,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          d.name,
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.3,
                            color: titleInk,
                          ),
                        ),
                        const SizedBox(height: 6),
                        metadata,
                      ],
                    ),
                  ),
                  if (revokeButton != null) ...[
                    const SizedBox(width: 12),
                    revokeButton,
                  ] else if (!d.isActive) ...[
                    const SizedBox(width: 12),
                    buildRevokedBadge(),
                  ],
                ],
              ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        hPad,
        14,
        hPad,
        18 + media.padding.bottom,
      ),
      children: [
        sectionHeading('Подключить контроллер / шлюз АСУ ТП'),
        IosGlassCard(
          padding: EdgeInsets.all(isNarrow ? 11 : 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              fieldLabel('Название шкафа / шлюза'),
              const SizedBox(height: 4),
              TextField(
                controller: _devNameCtrl,
                style: fieldTextStyle,
                decoration: fieldDecoration(),
              ),
              const SizedBox(height: 10),
              fieldLabel('Профиль протокола'),
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                initialValue: _devProfile,
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                iconEnabledColor: labelInk,
                dropdownColor:
                    isDark ? const Color(0xFF1E2433) : Colors.white,
                style: fieldTextStyle,
                decoration: fieldDecoration(
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: isNarrow ? 10 : 12,
                    vertical: isNarrow ? 8 : 9,
                  ),
                ),
                selectedItemBuilder: (ctx) => [
                  for (final item in profileItems)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          item.$2,
                          softWrap: true,
                          style: fieldTextStyle,
                        ),
                      ),
                    ),
                ],
                items: [
                  for (final item in profileItems)
                    DropdownMenuItem<String>(
                      value: item.$1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          item.$2,
                          softWrap: true,
                          style: fieldTextStyle,
                        ),
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _devProfile = v);
                },
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryBtnBg,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                    padding: EdgeInsets.symmetric(
                      horizontal: isNarrow ? 12 : 16,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: btnTextStyle,
                  ),
                  onPressed: _saving ? null : _createDevice,
                  child: LayoutBuilder(
                    builder: (ctx, constraints) {
                      final tp = TextPainter(
                        text: TextSpan(
                          text: 'Выпустить X-Telemetry-Key',
                          style: btnTextStyle,
                        ),
                        maxLines: 1,
                        textDirection: Directionality.of(ctx),
                        textScaler: media.textScaler,
                      )..layout();
                      final fitsOneLine = tp.width + 26 <= constraints.maxWidth;
                      if (fitsOneLine) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.vpn_key_rounded, size: 17),
                            const SizedBox(width: 7),
                            Text(
                              'Выпустить X-Telemetry-Key',
                              style: btnTextStyle,
                            ),
                          ],
                        );
                      }
                      return Semantics(
                        label: 'Выпустить X-Telemetry-Key',
                        excludeSemantics: true,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.vpn_key_rounded, size: 17),
                                const SizedBox(width: 6),
                                Text('Выпустить', style: btnTextStyle),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'X-Telemetry-Key',
                              softWrap: true,
                              textAlign: TextAlign.center,
                              style: btnTextStyle,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
              if (_newlyCreatedKey != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.green(context).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.green(context).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Сохраните ключ сейчас (показывается 1 раз):',
                        softWrap: true,
                        style: baseBodySmall.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: titleInk,
                        ),
                      ),
                      const SizedBox(height: 4),
                      SelectableText(
                        _newlyCreatedKey!,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: titleInk,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'POST $ingestUrl\nHeader: X-Telemetry-Key: $_newlyCreatedKey',
                        softWrap: true,
                        style: baseBodySmall.copyWith(
                          fontSize: 11.5,
                          color: labelInk,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: focusBorder,
                          ),
                          onPressed: () {
                            if (!_canConfigure) return;
                            Clipboard.setData(
                              ClipboardData(text: _newlyCreatedKey!),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('API-ключ скопирован'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 15),
                          label: const Text('Копировать ключ'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        sectionHeading('Активные шлюзы (${_devices.length})'),
        if (_loadingDevices)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else if (_devices.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Контроллеры ещё не добавлены. Выпустите ключ выше для онлайн-передачи данных.',
              softWrap: true,
              style: baseBodySmall.copyWith(
                fontSize: 13,
                height: 1.35,
                color: labelInk,
              ),
            ),
          )
        else
          IosGroupedSection(
            dividerIndent: isNarrow ? 12 : 16,
            children: [
              for (final d in _devices) buildDeviceRow(d),
            ],
          ),
      ],
    );
  }

  Widget _buildVisualTab(Color accent, Color onSurface) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final stackSegments = screenWidth < 380 * textScale;
    final hPad = isNarrow ? 12.0 : 16.0;

    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        hPad,
        14,
        hPad,
        18 + media.padding.bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            'Визуализация технологической схемы'.toUpperCase(),
            softWrap: true,
            style: baseBodySmall.copyWith(
              color: labelInk,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.55,
              height: 1.25,
            ),
          ),
        ),
        IosGlassCard(
          padding: EdgeInsets.all(isNarrow ? 11 : 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IosSegmentedControl<String>(
                segments: const {
                  'auto_25d': 'Авто 3D-разрез',
                  'custom_image': 'Свой 3D-рендер (URL)',
                },
                selected: _visualMode,
                columns: stackSegments ? 1 : 2,
                unselectedTextColor: labelInk,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _visualMode = v);
                },
              ),
              const SizedBox(height: 12),
              Text(
                _visualMode == 'auto_25d'
                    ? 'Встроенный фотореалистичный 3D-разрез котельной автоматически подбирается под реальное число котлов (1, 2, 3 или 4+) и узлов (Н, П, Г, Э).'
                    : 'Укажите URL собственного 3D-рендера котельной — поверх него будут отображаться те же живые пины и поповеры.',
                softWrap: true,
                style: baseBody.copyWith(
                  fontSize: 13.5,
                  height: 1.4,
                  color: labelInk,
                ),
              ),
              if (_visualMode == 'custom_image') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _customUrlCtrl,
                  decoration: InputDecoration(
                    labelText: 'URL 3D-иллюстрации котельной (PNG/JPG/WEBP)',
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: primaryBtnBg,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              padding: EdgeInsets.symmetric(
                horizontal: isNarrow ? 12 : 16,
                vertical: 12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: baseLabel.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            onPressed: _saving || _settings.hasWarning ? null : _saveVisualMode,
            icon: const Icon(Icons.check_rounded),
            label: const Text(
              'Применить режим схемы',
              softWrap: true,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _loadCommissioning() async {
    if (!_canConfigure) return;
    final request = ++_commissioningRequest;
    try {
      final c = await ref.read(telemetryServiceProvider).fetchCommissioning(widget.boilerHouseId);
      if (mounted && request == _commissioningRequest) {
        setState(() {
          _applyCommissioning(c);
          _loadingComm = false;
        });
      }
    } catch (_) {
      if (mounted && request == _commissioningRequest) setState(() => _loadingComm = false);
    }
  }

  Future<void> _saveCommissioning() async {
    if (!_canConfigure) return;
    setState(() => _saving = true);
    try {
      final updated = await ref.read(telemetryServiceProvider).updateCommissioning(
            widget.boilerHouseId,
            ifUnmodifiedSince: _commissioning?.updatedAt,
            currentStage: _commStage,
            points: _commPoints,
            hardwareSpecNotes: _commNotesCtrl.text.trim(),
          );
      if (mounted) {
        setState(() {
          ++_commissioningRequest;
          _applyCommissioning(updated);
          _saving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Паспорт дооснащения сохранён')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка сохранения дооснащения: $e')),
        );
      }
    }
  }

  Future<void> _loadDataQuality() async {
    if (!_canConfigure) return;
    final request = ++_qualityRequest;
    try {
      final dq = await ref.read(telemetryServiceProvider).fetchDataQuality(widget.boilerHouseId);
      if (mounted && request == _qualityRequest) {
        setState(() {
          _dataQuality = dq;
          _loadingDq = false;
        });
      }
    } catch (_) {
      if (mounted && request == _qualityRequest) setState(() => _loadingDq = false);
    }
  }

  Future<void> _sendTestPacket() async {
    if (!_canConfigure) return;
    if (_sendingTestPacket) return;
    setState(() => _sendingTestPacket = true);
    try {
      await ref.read(telemetryServiceProvider).sendTestPacket(widget.boilerHouseId);
      if (!_canConfigure) return;
      await ref.read(boilerDigitalTwinProvider(widget.boilerHouseId).notifier).refresh();
      await _loadDataQuality();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Тестовый пакет проверен без записи в историю и изменения показаний')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка отправки тестового пакета: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sendingTestPacket = false);
    }
  }

  String _nextPointStatus(String current) {
    switch (current) {
      case 'missing':
        return 'planned';
      case 'planned':
        return 'installed';
      case 'installed':
        return 'verified';
      default:
        return 'missing';
    }
  }

  (String, Color) _pointStatusMeta(BuildContext ctx, String st) {
    final isDark = Theme.of(ctx).brightness == Brightness.dark;
    switch (st) {
      case 'verified':
        return (
          'Проверен',
          isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534),
        );
      case 'installed':
        return (
          'Смонтирован',
          isDark ? const Color(0xFF60A5FA) : const Color(0xFF0052B4),
        );
      case 'planned':
        return (
          'В плане',
          isDark ? const Color(0xFFFBBF24) : const Color(0xFF9A3412),
        );
      default:
        return (
          'Нет датчика',
          isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
        );
    }
  }

  String _gatewayPreviewTab = 'owen'; // owen | lers | curl | python

  Widget _buildCommissioningTab(Color accent, Color onSurface) {
    if (_loadingComm) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }
    const stages = <(int, String, String)>[
      (1, '01', 'Обследование'),
      (2, '02', 'Подбор'),
      (3, '03', 'Монтаж'),
      (4, '04', 'Подключена'),
    ];
    final totalPts = _commPoints.length;
    final installedPts =
        _commPoints.where((p) => p.status == 'installed' || p.status == 'verified').length;
    final verifiedPts = _commPoints.where((p) => p.status == 'verified').length;
    final liveReadiness = totalPts > 0
        ? (((installedPts * 0.5) + (verifiedPts * 0.5)) / totalPts) * 100.0
        : (_commissioning?.readinessPct ?? 0.0);

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final hPad = isNarrow ? 12.0 : 16.0;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final greenInk =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534);
    final accentInk =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF0052B4);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final focusBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final dividerInk =
        isDark ? const Color(0xFF2D364A) : const Color(0xFFE2E8F0);
    final readinessColor = liveReadiness >= 85 ? greenInk : accentInk;

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    Widget sectionHeading(String title) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          title.toUpperCase(),
          softWrap: true,
          style: baseBodySmall.copyWith(
            color: labelInk,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.55,
            height: 1.25,
          ),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        hPad,
        14,
        hPad,
        18 + media.padding.bottom,
      ),
      children: [
        sectionHeading('4 этапа дооснащения котельной'),
        IosGlassCard(
          padding: EdgeInsets.all(isNarrow ? 11 : 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (ctx, box) {
                  final singleCol = box.maxWidth < 260 * textScale;
                  final twoByTwo =
                      !singleCol && box.maxWidth < 460 * textScale;

                  Widget stageTile(
                    int num,
                    String code,
                    String title, {
                    required bool horizontal,
                  }) {
                    final active = _commStage == num;
                    final passed = _commStage > num;
                    final col = passed ? greenInk : (active ? accentInk : labelInk);
                    final tileBg = active
                        ? accentInk.withAlpha(isDark ? 44 : 22)
                        : (passed
                            ? greenInk.withAlpha(isDark ? 30 : 20)
                            : fieldFill);
                    final tileBorder = active
                        ? accentInk.withAlpha(isDark ? 160 : 150)
                        : (passed
                            ? greenInk.withAlpha(isDark ? 110 : 95)
                            : fieldBorder.withAlpha(isDark ? 120 : 110));

                    Widget indicator() {
                      if (passed) {
                        return Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: greenInk,
                        );
                      }
                      if (active) {
                        return Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: accentInk,
                            shape: BoxShape.circle,
                          ),
                        );
                      }
                      return const SizedBox.shrink();
                    }

                    return Semantics(
                      button: true,
                      selected: active,
                      child: Material(
                        color: tileBg,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _commStage = num);
                          },
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: horizontal ? 11 : 10,
                              vertical: horizontal ? 9 : 9,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: tileBorder,
                                width: active ? 1.25 : 0.9,
                              ),
                            ),
                            child: horizontal
                                ? Row(
                                    children: [
                                      Text(
                                        code,
                                        style: baseLabel.copyWith(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                          color: col,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          title,
                                          softWrap: true,
                                          style: baseBody.copyWith(
                                            fontSize: 13,
                                            fontWeight: active
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                            height: 1.25,
                                            color: active || passed
                                                ? titleInk
                                                : labelInk,
                                          ),
                                        ),
                                      ),
                                      if (passed || active) ...[
                                        const SizedBox(width: 8),
                                        indicator(),
                                      ],
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            code,
                                            style: baseLabel.copyWith(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: col,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          indicator(),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        title,
                                        softWrap: true,
                                        style: baseBody.copyWith(
                                          fontSize: 12.5,
                                          fontWeight: active
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          height: 1.25,
                                          color: active || passed
                                              ? titleInk
                                              : labelInk,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    );
                  }

                  if (singleCol) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < stages.length; i++) ...[
                          if (i > 0) const SizedBox(height: 6),
                          stageTile(
                            stages[i].$1,
                            stages[i].$2,
                            stages[i].$3,
                            horizontal: true,
                          ),
                        ],
                      ],
                    );
                  }
                  if (twoByTwo) {
                    return Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: stageTile(
                                stages[0].$1,
                                stages[0].$2,
                                stages[0].$3,
                                horizontal: false,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: stageTile(
                                stages[1].$1,
                                stages[1].$2,
                                stages[1].$3,
                                horizontal: false,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: stageTile(
                                stages[2].$1,
                                stages[2].$2,
                                stages[2].$3,
                                horizontal: false,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: stageTile(
                                stages[3].$1,
                                stages[3].$2,
                                stages[3].$3,
                                horizontal: false,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      for (int i = 0; i < stages.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: stageTile(
                            stages[i].$1,
                            stages[i].$2,
                            stages[i].$3,
                            horizontal: false,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      'Готовность точек (смонт. $installedPts · пров. $verifiedPts из $totalPts)',
                      softWrap: true,
                      style: baseBodySmall.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        height: 1.3,
                        color: labelInk,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${TelemetryFormat.numRu(liveReadiness)}%',
                    style: baseLabel.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: readinessColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 7,
                  value: (liveReadiness / 100.0).clamp(0.0, 1.0),
                  backgroundColor: dividerInk,
                  valueColor: AlwaysStoppedAnimation(readinessColor),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        sectionHeading('Чек-лист точек измерения (тап — сменить статус)'),
        IosGlassCard(
          padding: EdgeInsets.symmetric(
            horizontal: isNarrow ? 11 : 13,
            vertical: 4,
          ),
          child: Column(
            children: [
              for (int i = 0; i < _commPoints.length; i++) ...[
                if (i > 0) Divider(height: 1, color: dividerInk),
                Builder(
                  builder: (ctx) {
                    final pt = _commPoints[i];
                    final (stLabel, stCol) = _pointStatusMeta(ctx, pt.status);
                    final subtitleText =
                        pt.sensorModel != null && pt.sensorModel!.isNotEmpty
                            ? '${pt.group} · ${pt.sensorModel}'
                            : pt.group;
                    final pill = IosStatusPill(
                      label: stLabel,
                      color: stCol,
                      showDot: true,
                    );
                    return Semantics(
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            final next =
                                List<CommissioningPointModel>.from(_commPoints);
                            next[i] = pt.copyWith(
                              status: _nextPointStatus(pt.status),
                            );
                            _commPoints = next;
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: isNarrow
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      pt.label,
                                      softWrap: true,
                                      style: baseBody.copyWith(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.3,
                                        color: titleInk,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          subtitleText,
                                          softWrap: true,
                                          style: baseBodySmall.copyWith(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            height: 1.25,
                                            color: labelInk,
                                          ),
                                        ),
                                        pill,
                                      ],
                                    ),
                                  ],
                                )
                              : Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            pt.label,
                                            softWrap: true,
                                            style: baseBody.copyWith(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              height: 1.3,
                                              color: titleInk,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            subtitleText,
                                            softWrap: true,
                                            style: baseBodySmall.copyWith(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              height: 1.25,
                                              color: labelInk,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    pill,
                                  ],
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Text(
            'Спецификация шкафа, датчиков и линии связи',
            softWrap: true,
            style: baseBodySmall.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: labelInk,
            ),
          ),
        ),
        TextField(
          controller: _commNotesCtrl,
          maxLines: 3,
          style: baseBody.copyWith(
            fontSize: 14,
            height: 1.35,
            color: titleInk,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: fieldFill,
            contentPadding: EdgeInsets.symmetric(
              horizontal: isNarrow ? 10 : 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: fieldBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: fieldBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: focusBorder, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: primaryBtnBg,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              padding: EdgeInsets.symmetric(
                horizontal: isNarrow ? 12 : 16,
                vertical: 12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              textStyle: baseLabel.copyWith(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            onPressed: _saving || _settings.hasWarning ? null : _saveCommissioning,
            icon: const Icon(Icons.save_rounded),
            label: const Text(
              'Сохранить паспорт дооснащения',
              softWrap: true,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDataQualityTab(Color accent, Color onSurface) {
    if (_loadingDq) {
      return const Center(child: CircularProgressIndicator.adaptive());
    }
    final dq = _dataQuality;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final stackHeader = screenWidth < 380 * textScale;
    final stackActions = screenWidth < 400 * textScale;
    final hPad = isNarrow ? 12.0 : 16.0;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final greenInk =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534);
    final orangeInk =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFF9A3412);
    final redInk =
        isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
    final accentInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final score = dq?.score ?? 0;
    final scoreColor = score >= 85 ? greenInk : (score >= 65 ? orangeInk : redInk);
    final gradeLabel = switch (dq?.grade) {
      'excellent' => 'Отлично',
      'good' => 'Хорошо',
      'degraded' => 'Требует проверки',
      _ => 'Нет данных',
    };
    final owenJson = dq != null && dq.gatewayConfigs['owen_plc210'] != null
        ? const JsonEncoder.withIndent('  ').convert(dq.gatewayConfigs['owen_plc210'])
        : '';
    final peJson = dq?.gatewayConfigs['owen_pe210'] == null
        ? ''
        : const JsonEncoder.withIndent('  ').convert(dq!.gatewayConfigs['owen_pe210']);
    final lersJson = dq != null && dq.gatewayConfigs['lers_uchet'] != null
        ? const JsonEncoder.withIndent('  ').convert(dq.gatewayConfigs['lers_uchet'])
        : '';
    final curlCmd = dq?.gatewayConfigs['curl_example']?.toString() ?? '';
    final pyCmd = dq?.gatewayConfigs['python_example']?.toString() ?? '';

    final activeSnippet = switch (_gatewayPreviewTab) {
      'pe' => peJson,
      'lers' => lersJson,
      'curl' => curlCmd,
      'python' => pyCmd,
      _ => owenJson,
    };

    Widget sectionHeading(String title) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          title.toUpperCase(),
          softWrap: true,
          style: baseBodySmall.copyWith(
            color: labelInk,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.55,
            height: 1.25,
          ),
        ),
      );
    }

    final scoreBox = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 72, minHeight: 58),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: scoreColor.withValues(alpha: isDark ? 0.14 : 0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: scoreColor.withValues(alpha: isDark ? 0.55 : 0.45),
            width: 1.4,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          '$score%',
          style: baseLabel.copyWith(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            height: 1.1,
            color: scoreColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );

    final gradePill = IosStatusPill(
      label: gradeLabel,
      color: scoreColor,
      showDot: true,
    );

    final uptimeText = Text(
      'Аптайм пакетов: ${TelemetryFormat.numRu(dq?.packetsUptimePct ?? 0)}%',
      softWrap: true,
      style: baseBody.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        height: 1.3,
        color: titleInk,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    final samplesText = Text(
      'Реальных точек за 24 ч: ${dq?.samples24h ?? 0}',
      softWrap: true,
      style: baseBodySmall.copyWith(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        height: 1.3,
        color: labelInk,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    final sendTestBtn = FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        backgroundColor: primaryBtnBg,
        foregroundColor: Colors.white,
        minimumSize: Size(stackActions ? double.infinity : 0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      ),
      onPressed: _sendingTestPacket ? null : _sendTestPacket,
      icon: _sendingTestPacket
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.send_rounded, size: 15),
      label: const Text(
        'Отправить тестовый пакет',
        softWrap: true,
        textAlign: TextAlign.center,
      ),
    );

    final recalcBtn = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: accentInk,
        side: BorderSide(color: fieldBorder, width: 1.1),
        minimumSize: Size(stackActions ? double.infinity : 0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
      ),
      onPressed: _loadDataQuality,
      icon: const Icon(Icons.refresh_rounded, size: 15),
      label: const Text(
        'Пересчитать',
        softWrap: true,
        textAlign: TextAlign.center,
      ),
    );

    return ListView(
      padding: EdgeInsets.fromLTRB(
        hPad,
        14,
        hPad,
        18 + media.padding.bottom,
      ),
      children: [
        sectionHeading('Индекс достоверности телеметрии (24 ч)'),
        IosGlassCard(
          padding: EdgeInsets.all(isNarrow ? 12 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stackHeader) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    scoreBox,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: gradePill,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                uptimeText,
                const SizedBox(height: 3),
                samplesText,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    scoreBox,
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          gradePill,
                          const SizedBox(height: 6),
                          uptimeText,
                          const SizedBox(height: 2),
                          samplesText,
                        ],
                      ),
                    ),
                  ],
                ),
              if (dq != null && dq.samples24h > 0) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    IosStatusPill(
                      label: dq.flatlineChannels.isEmpty
                          ? 'Залипаний нет'
                          : 'Залипание: ${dq.flatlineChannels.length} кан.',
                      color: dq.flatlineChannels.isEmpty ? greenInk : orangeInk,
                      showDot: true,
                    ),
                    IosStatusPill(
                      label: dq.flowImbalanceDetected
                          ? 'Невязка расхода'
                          : 'Баланс расхода OK',
                      color: dq.flowImbalanceDetected ? orangeInk : greenInk,
                      showDot: true,
                    ),
                    IosStatusPill(
                      label: dq.efficiencyAnomalyDetected
                          ? 'Аномалия КПД'
                          : 'Теплобаланс OK',
                      color: dq.efficiencyAnomalyDetected ? redInk : greenInk,
                      showDot: true,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              if (stackActions)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: double.infinity, child: sendTestBtn),
                    const SizedBox(height: 8),
                    SizedBox(width: double.infinity, child: recalcBtn),
                  ],
                )
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    sendTestBtn,
                    recalcBtn,
                  ],
                ),
            ],
          ),
        ),
        if (dq != null && dq.issues.isNotEmpty) ...[
          const SizedBox(height: 14),
          sectionHeading('Выявленные замечания по датчикам'),
          for (final iss in dq.issues) ...[
            IosGlassCard(
              padding: EdgeInsets.all(isNarrow ? 12 : 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IosSquircleIcon(
                    icon: iss.severity == 'critical'
                        ? Icons.error_outline_rounded
                        : Icons.warning_amber_rounded,
                    color: iss.severity == 'critical' ? redInk : orangeInk,
                    size: 30,
                    iconSize: 17,
                    soft: true,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          iss.message,
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1.3,
                            color: iss.severity == 'critical'
                                ? redInk
                                : orangeInk,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          iss.recommendation,
                          softWrap: true,
                          style: baseBodySmall.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            height: 1.35,
                            color: labelInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ] else if (dq != null && dq.samples24h > 0) ...[
          const SizedBox(height: 14),
          IosGlassCard(
            child: IosEmptyState(
              icon: Icons.verified_rounded,
              iconColor: greenInk,
              title: 'Замечаний по датчикам нет',
              subtitle: 'Все каналы телеметрии в физических пределах, залипаний и невязок не выявлено.',
            ),
          ),
        ],
        if (owenJson.isNotEmpty || peJson.isNotEmpty || lersJson.isNotEmpty || curlCmd.isNotEmpty || pyCmd.isNotEmpty) ...[
          const SizedBox(height: 14),
          sectionHeading('Шаблоны интеграции ОВЕН и ЛЭРС'),
          IosGlassCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IosSegmentedControl<String>(
                  segments: {
                    'owen': 'ПЛК210',
                    if (peJson.isNotEmpty) 'pe': 'ПЭ210',
                    'lers': 'ЛЭРС',
                    'curl': 'curl',
                    'python': 'Python',
                  },
                  selected: _gatewayPreviewTab,
                  unselectedTextColor: labelInk,
                  onChanged: (v) {
                    HapticFeedback.selectionClick();
                    setState(() => _gatewayPreviewTab = v);
                  },
                ),
                const SizedBox(height: 10),
                if (activeSnippet.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.black.withValues(alpha: 0.035),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SelectableText(
                      activeSnippet,
                      style: const TextStyle(fontSize: 11, fontFamily: 'monospace', height: 1.35),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: activeSnippet));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Шаблон конфигурации скопирован')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text('Копировать шаблон', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
