/// Мастер замены / модернизации узла или запчасти («Было → Стало»).
///
/// Кроссплатформенный (Web/Mobile), переиспользуется из `EquipmentUnitDetailSheet`
/// и напрямую из карточки аварийного инцидента (`IncidentDetailScreen`).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/equipment_models.dart';
import '../../services/equipment_service.dart';
import '../../services/realtime_event_bus.dart';
import '../../utils/realtime_screen_mixin.dart';

/// Открывает диалог транзакционной замены / модернизации запчасти.
Future<ComponentReplaceResponseModel?> showComponentReplaceDialog(
  BuildContext context, {
  required EquipmentComponentModel component,
  int? incidentId,
  int? incidentDefectId,
  String? initialReason,
}) {
  return showDialog<ComponentReplaceResponseModel>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ComponentReplaceDialog(
      component: component,
      incidentId: incidentId,
      incidentDefectId: incidentDefectId,
      initialReason: initialReason ?? (incidentId != null ? 'emergency' : 'wear'),
    ),
  );
}

/// Чистый расчёт превью дельты «Было → Стало» (экспортируется для unit-тестов).
({String eventType, String label, double? deltaPercent}) computeReplacePreviewDelta({
  required EquipmentComponentModel oldComp,
  double? newThermalKw,
  double? newElectricKw,
  double? newFlowM3H,
}) {
  final pairs = <(String, double?, double?)>[
    ('Тепл. мощность', oldComp.thermalPowerKw, newThermalKw ?? oldComp.thermalPowerKw),
    ('Эл. мощность', oldComp.electricPowerKw, newElectricKw ?? oldComp.electricPowerKw),
    ('Подача', oldComp.flowRateM3H, newFlowM3H ?? oldComp.flowRateM3H),
  ];
  for (final (_, oldVal, newVal) in pairs) {
    if (oldVal != null && newVal != null && oldVal > 0) {
      if ((newVal - oldVal).abs() > 1e-6) {
        final pct = ((newVal - oldVal) / oldVal) * 100.0;
        final rounded = double.parse(pct.toStringAsFixed(1));
        if (newVal > oldVal) {
          return (
            eventType: 'upgraded',
            label: 'Усиление (+${rounded.toStringAsFixed(1)}%)',
            deltaPercent: rounded,
          );
        }
        return (
          eventType: 'downgraded',
          label: 'Снижение (${rounded.toStringAsFixed(1)}%)',
          deltaPercent: rounded,
        );
      }
    }
  }
  return (eventType: 'replaced', label: 'Замена (аналог)', deltaPercent: null);
}

class _ComponentReplaceDialog extends ConsumerStatefulWidget {
  final EquipmentComponentModel component;
  final int? incidentId;
  final int? incidentDefectId;
  final String initialReason;

  const _ComponentReplaceDialog({
    required this.component,
    this.incidentId,
    this.incidentDefectId,
    required this.initialReason,
  });

  @override
  ConsumerState<_ComponentReplaceDialog> createState() =>
      _ComponentReplaceDialogState();
}

class _ComponentReplaceDialogState
    extends ConsumerState<_ComponentReplaceDialog>
    with RealtimeScreenMixin<_ComponentReplaceDialog> {
  late EquipmentComponentModel _current;
  int _request = 0;
  bool _checking = false;
  bool _removed = false;
  bool _review = false;
  bool _failed = false;

  bool get _canReplace => !_submitting && !_checking && !_removed && !_review && !_failed;
  late final TextEditingController _manufacturerCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _skuCtrl;
  late final TextEditingController _serialCtrl;
  late final TextEditingController _thermalKwCtrl;
  late final TextEditingController _electricKwCtrl;
  late final TextEditingController _flowCtrl;
  late final TextEditingController _headCtrl;
  late final TextEditingController _dnCtrl;
  late final TextEditingController _pressureCtrl;
  late final TextEditingController _notesCtrl;

  late String _reason;
  String _disposition = 'scrapped';
  bool _recalculatePower = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final c = widget.component;
    _current = c;
    if (c.id != null && c.id! > 0) {
      subscribeRealtime(
        const {'equipment_component', 'boiler_equipment_unit', 'incident_equipment_defect'},
        where: (event) {
          if (event.isBulkReload) return affectsBoilerHouse(event, c.boilerHouseId);
          if (event.entityType == 'equipment_component') return event.affectsId(c.id!);
          if (event.entityType == 'incident_equipment_defect') {
            return widget.incidentDefectId != null && event.affectsId(widget.incidentDefectId!);
          }
          return c.equipmentUnitId != null && event.affectsId(c.equipmentUnitId!);
        },
        onEvents: (events) {
          if (events.any((event) => event.action == RealtimeAction.delete &&
              const {'equipment_component', 'boiler_equipment_unit', 'incident_equipment_defect'}
                  .contains(event.entityType))) {
            ++_request;
            setState(() {
              _removed = true;
              _checking = false;
            });
          } else {
            _refreshSource();
          }
        },
      );
    }
    _reason = widget.initialReason;
    _manufacturerCtrl = TextEditingController(text: c.manufacturer ?? '');
    _modelCtrl = TextEditingController(text: c.model ?? '');
    _skuCtrl = TextEditingController(text: c.articleSku ?? '');
    _serialCtrl = TextEditingController();
    _thermalKwCtrl = TextEditingController(
      text: c.thermalPowerKw != null ? c.thermalPowerKw!.toString() : '',
    );
    _electricKwCtrl = TextEditingController(
      text: c.electricPowerKw != null ? c.electricPowerKw!.toString() : '',
    );
    _flowCtrl = TextEditingController(
      text: c.flowRateM3H != null ? c.flowRateM3H!.toString() : '',
    );
    _headCtrl = TextEditingController(
      text: c.headM != null ? c.headM!.toString() : '',
    );
    _dnCtrl = TextEditingController(text: c.dnMm != null ? '${c.dnMm}' : '');
    _pressureCtrl = TextEditingController(
      text: c.pressureMpa != null ? c.pressureMpa!.toString() : '',
    );
    _notesCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _manufacturerCtrl.dispose();
    _modelCtrl.dispose();
    _skuCtrl.dispose();
    _serialCtrl.dispose();
    _thermalKwCtrl.dispose();
    _electricKwCtrl.dispose();
    _flowCtrl.dispose();
    _headCtrl.dispose();
    _dnCtrl.dispose();
    _pressureCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  double? _parseDouble(TextEditingController ctrl) {
    final t = ctrl.text.trim().replaceAll(',', '.');
    if (t.isEmpty) return null;
    return double.tryParse(t);
  }

  int? _parseInt(TextEditingController ctrl) {
    final t = ctrl.text.trim();
    if (t.isEmpty) return null;
    return int.tryParse(t);
  }

  Future<void> _refreshSource() async {
    if (_removed) return;
    final request = ++_request;
    final id = _current.equipmentUnitId;
    if (id == null) {
      setState(() => _removed = true);
      return;
    }
    setState(() => _checking = true);
    try {
      final detail = await ref.read(equipmentServiceProvider)
          .getUnitDetail(id, includeArchived: true, allowOfflineFallback: false);
      if (!mounted || request != _request) return;
      final fresh = detail.components.where((c) => c.id == _current.id).firstOrNull;
      setState(() {
        _checking = false;
        _failed = false;
        if (fresh == null || fresh.isArchived) {
          _removed = true;
        } else {
          if (fresh.updatedAt == null || fresh.updatedAt != _current.updatedAt) _review = true;
          _current = fresh;
        }
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _checking = false;
        _failed = true;
      });
    }
  }

  Future<void> _submit() async {
    if (!_canReplace) return;
    final compId = _current.id;
    if (compId == null || compId <= 0) {
      setState(() => _error = 'Деталь ещё не синхронизирована с сервером.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await ref.read(equipmentServiceProvider).replaceComponent(
            compId,
            manufacturer: _manufacturerCtrl.text.trim().isEmpty
                ? null
                : _manufacturerCtrl.text.trim(),
            model: _modelCtrl.text.trim().isEmpty ? null : _modelCtrl.text.trim(),
            articleSku:
                _skuCtrl.text.trim().isEmpty ? null : _skuCtrl.text.trim(),
            serialNumber: _serialCtrl.text.trim().isEmpty
                ? null
                : _serialCtrl.text.trim(),
            thermalPowerKw: _parseDouble(_thermalKwCtrl),
            electricPowerKw: _parseDouble(_electricKwCtrl),
            flowRateM3H: _parseDouble(_flowCtrl),
            headM: _parseDouble(_headCtrl),
            dnMm: _parseInt(_dnCtrl),
            pressureMpa: _parseDouble(_pressureCtrl),
            reason: _reason,
            oldPartDisposition: _disposition,
            incidentId: widget.incidentId,
            incidentDefectId: widget.incidentDefectId,
            recalculateUnitPower: _recalculatePower,
            notes:
                _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).pop(res);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = 'Ошибка замены: $e';
        });
      }
    }
  }

  Color _previewPillBg(String eventType) {
    switch (eventType) {
      case 'upgraded':
        return const Color(0xFF15803D);
      case 'downgraded':
        return const Color(0xFFB45309);
      case 'replaced':
        return const Color(0xFF1D4ED8);
      default:
        return const Color(0xFF334155);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _current;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final singleColumn = screenWidth < 500 * textScale;
    final stackActions = screenWidth < 460 * textScale;

    final preview = computeReplacePreviewDelta(
      oldComp: c,
      newThermalKw: _parseDouble(_thermalKwCtrl),
      newElectricKw: _parseDouble(_electricKwCtrl),
      newFlowM3H: _parseDouble(_flowCtrl),
    );
    final pillBg = _previewPillBg(preview.eventType);
    final previewSurface = Color.alphaBlend(
      pillBg.withAlpha(isDark ? 34 : 18),
      cs.surface,
    );
    final previewBorder = pillBg.withAlpha(isDark ? 120 : 90);

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final dividerInk =
        isDark ? const Color(0xFF2D364A) : const Color(0xFFE2E8F0);
    final actionInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
    final headerIconInk =
        isDark ? const Color(0xFF5EEAD4) : const Color(0xFF0F766E);
    const confirmBtnBg = Color(0xFF0F766E);
    final errorInk =
        isDark ? const Color(0xFFFF8A80) : const Color(0xFFB91C1C);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseBodySmall = theme.textTheme.bodySmall ?? baseBody;
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;
    final baseTitle = theme.textTheme.titleMedium ?? baseLabel;

    final fieldTextStyle = baseBody.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 1.25,
      color: titleInk,
    );
    final numericTextStyle = fieldTextStyle.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    InputDecoration fieldDecoration() {
      return InputDecoration(
        isDense: true,
        filled: true,
        fillColor: fieldFill,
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

    final cancelBtn = OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: actionInk,
        side: BorderSide(color: fieldBorder),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      onPressed: _submitting ? null : () => Navigator.of(context).pop(),
      child: const Text('Отмена'),
    );

    final confirmBtn = FilledButton.icon(
      key: const ValueKey('replace_confirm_btn'),
      style: FilledButton.styleFrom(
        backgroundColor: confirmBtnBg,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      ),
      onPressed: _canReplace ? _submit : null,
      icon: _submitting
          ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.check_rounded, size: 18),
      label: const Text(
        'Заменить и записать в журнал',
        softWrap: true,
        textAlign: TextAlign.center,
      ),
    );

    final hPad = isNarrow ? 14.0 : 20.0;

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
        constraints: const BoxConstraints(maxWidth: 500),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.swap_horiz_rounded,
                      color: headerIconInk,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Замена / модернизация',
                          softWrap: true,
                          style: baseTitle.copyWith(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                            color: titleInk,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.slotName,
                          softWrap: true,
                          style: baseBodySmall.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            height: 1.3,
                            color: labelInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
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
                    if (_checking) ...[
                      const LinearProgressIndicator(),
                      const SizedBox(height: 8),
                    ],
                    if (_removed) ...[
                      Text(
                        'Замена недоступна. Заново откройте карточку оборудования.',
                        style: baseBodySmall.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: errorInk,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ] else if (_failed) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: _refreshSource,
                          child: const Text('Повторить проверку детали'),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ] else if (_review) ...[
                      Text(
                        'Деталь изменена на другом устройстве. Проверьте исходные параметры и свой ввод.',
                        style: baseBodySmall.copyWith(
                          fontSize: 12.5,
                          color: labelInk,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => setState(() => _review = false),
                          child: const Text('Параметры проверены'),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    // Живое превью «Было → Стало»
                    Container(
                      key: const ValueKey('replace_delta_preview_box'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: previewSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: previewBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: pillBg,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  preview.label,
                                  style: baseLabel.copyWith(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (widget.incidentId != null)
                                Text(
                                  'По инциденту #${widget.incidentId}',
                                  style: baseBodySmall.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: labelInk,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Было: ${c.manufacturer ?? ''} ${c.model ?? '—'}'
                            '${c.specsSummaryLine.isNotEmpty ? ' (${c.specsSummaryLine})' : ''}',
                            softWrap: true,
                            style: baseBodySmall.copyWith(
                              fontSize: 12.5,
                              height: 1.35,
                              color: titleInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    fieldPair(
                      buildDropdown(
                        label: 'Причина замены',
                        value: _reason,
                        entries: EquipmentCatalogs.changeReasonLabels,
                        onChanged: (v) {
                          if (v != null) setState(() => _reason = v);
                        },
                      ),
                      buildDropdown(
                        label: 'Судьба старой детали',
                        value: _disposition,
                        entries: EquipmentCatalogs.dispositionLabels,
                        onChanged: (v) {
                          if (v != null) setState(() => _disposition = v);
                        },
                      ),
                    ),
                    const SizedBox(height: 10),

                    fieldPair(
                      labeledField(
                        'Производитель',
                        TextField(
                          controller: _manufacturerCtrl,
                          style: fieldTextStyle,
                          decoration: fieldDecoration(),
                        ),
                      ),
                      labeledField(
                        'Новая модель',
                        TextField(
                          controller: _modelCtrl,
                          style: fieldTextStyle,
                          decoration: fieldDecoration(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    fieldPair(
                      labeledField(
                        'Артикул (SKU)',
                        TextField(
                          controller: _skuCtrl,
                          style: numericTextStyle,
                          decoration: fieldDecoration(),
                        ),
                      ),
                      labeledField(
                        'Серийный № новой',
                        TextField(
                          controller: _serialCtrl,
                          style: numericTextStyle,
                          decoration: fieldDecoration(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    fieldPair(
                      labeledField(
                        'Тепл. мощность (кВт)',
                        TextField(
                          key: const ValueKey('replace_thermal_kw_field'),
                          controller: _thermalKwCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          style: numericTextStyle,
                          decoration: fieldDecoration(),
                        ),
                      ),
                      labeledField(
                        'Эл. мощность (кВт)',
                        TextField(
                          controller: _electricKwCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          style: numericTextStyle,
                          decoration: fieldDecoration(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    fieldPair(
                      labeledField(
                        'Подача (м³/ч)',
                        TextField(
                          controller: _flowCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          style: numericTextStyle,
                          decoration: fieldDecoration(),
                        ),
                      ),
                      labeledField(
                        'Напор (м)',
                        TextField(
                          controller: _headCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: numericTextStyle,
                          decoration: fieldDecoration(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    fieldPair(
                      labeledField(
                        'Ду (мм)',
                        TextField(
                          controller: _dnCtrl,
                          keyboardType: TextInputType.number,
                          style: numericTextStyle,
                          decoration: fieldDecoration(),
                        ),
                      ),
                      labeledField(
                        'Давление (МПа)',
                        TextField(
                          controller: _pressureCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: numericTextStyle,
                          decoration: fieldDecoration(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),

                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        'Пересчитать фактическую мощность котла',
                        softWrap: true,
                        style: baseLabel.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: titleInk,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Старая деталь уйдёт в архив, пин со схемы перенесётся на новую',
                          softWrap: true,
                          style: baseBodySmall.copyWith(
                            fontSize: 12,
                            height: 1.3,
                            color: labelInk,
                          ),
                        ),
                      ),
                      value: _recalculatePower,
                      onChanged: (v) => setState(() => _recalculatePower = v),
                    ),
                    const SizedBox(height: 8),

                    labeledField(
                      'Комментарий к замене',
                      TextField(
                        controller: _notesCtrl,
                        maxLines: 2,
                        style: fieldTextStyle,
                        decoration: fieldDecoration(),
                      ),
                    ),

                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        softWrap: true,
                        style: baseBodySmall.copyWith(
                          color: errorInk,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: dividerInk),
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 12),
              child: stackActions
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        cancelBtn,
                        const SizedBox(height: 8),
                        confirmBtn,
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        cancelBtn,
                        const SizedBox(width: 10),
                        confirmBtn,
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
