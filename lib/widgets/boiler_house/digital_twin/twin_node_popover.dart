/// Плавающие стеклянные мини-карточки (поповеры) для узлов (`1..N`, `Н`, `П`, `Г`, `Э`)
/// и трубопроводов (`Подача`, `Обратка`, `Газ`, `Подпитка`) на 3D-сцене Цифрового двойника котельной.
library;

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/telemetry_models.dart';
import '../../../utils/app_theme.dart';
import '../../ios_ui.dart';

enum TwinPipeKind {
  supply,
  returnPipe,
  gas,
  makeup;

  String get title {
    switch (this) {
      case TwinPipeKind.supply:
        return 'Подающий трубопровод';
      case TwinPipeKind.returnPipe:
        return 'Обратный трубопровод';
      case TwinPipeKind.gas:
        return 'Газопровод (ГРУ → горелки)';
      case TwinPipeKind.makeup:
        return 'Линия подпитки и ХВО';
    }
  }

  String get trendNodeKey {
    switch (this) {
      case TwinPipeKind.supply:
        return 'pipe_supply';
      case TwinPipeKind.returnPipe:
        return 'pipe_return';
      case TwinPipeKind.gas:
        return 'pipe_gas';
      case TwinPipeKind.makeup:
        return 'pipe_makeup';
    }
  }

  Color accentColor(BuildContext context) {
    switch (this) {
      case TwinPipeKind.supply:
        return AppTheme.red(context);
      case TwinPipeKind.returnPipe:
        return AppTheme.accent(context);
      case TwinPipeKind.gas:
        return AppTheme.orange(context);
      case TwinPipeKind.makeup:
        return const Color(0xFF0D9488);
    }
  }
}

/// Тёмная стеклянная мини-карточка узла при клике по котлу/агрегату на 3D-разрезе
/// (название, статус, причина аварии, 3 живых показателя, сетка 2×2 «Инвентарный № / Наработка / ТО»,
/// кнопки «Показать тренд» и «Карточка объекта»).
class TwinNodePopoverCard extends StatelessWidget {
  final UnitTelemetryModel unit;
  final BoilerTelemetryEventModel? activeEvent;
  final VoidCallback onClose;
  final VoidCallback? onShowTrend;
  final VoidCallback? onOpenPassport;

  const TwinNodePopoverCard({
    super.key,
    required this.unit,
    this.activeEvent,
    required this.onClose,
    this.onShowTrend,
    this.onOpenPassport,
  });

  static String formatDateRu(DateTime? dt) {
    if (dt == null) return '—';
    final l = dt.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.day)}.${two(l.month)}.${l.year}';
  }

  static String fallbackInventoryNumber(UnitTelemetryModel unit) {
    if (unit.inventoryNumber != null && unit.inventoryNumber!.trim().isNotEmpty) {
      return unit.inventoryNumber!.trim();
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    final isFault = unit.isFault || (activeEvent?.isSevere ?? false);
    final isWarning = !isFault && (unit.isWarning || (activeEvent != null && activeEvent!.severity == 'warning'));
    final alertReason = (unit.faultText != null && unit.faultText!.isNotEmpty)
        ? unit.faultText!
        : (activeEvent?.title ?? '');
    final statusColor = isFault
        ? const Color(0xFFFF453A)
        : (isWarning
            ? const Color(0xFFFFB340)
            : (unit.state == 'running'
                ? const Color(0xFF2DD4BF)
                : const Color(0xFF94A3B8)));

    const surfaceBg = Color(0xFF17222D);
    const mutedText = Color(0xFFCBD5E1);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 382),
      child: ClipRRect(
        key: ValueKey('twin_node_popover_${unit.nodeKey}'),
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            decoration: BoxDecoration(
              color: surfaceBg.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isFault
                    ? const Color(0xFFEF4444).withValues(alpha: 0.42)
                    : Colors.white.withValues(alpha: 0.16),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.42),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final cardW = constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : 382.0;
                final isNarrowCard = cardW < 330;
                final hPad = isNarrowCard ? 12.0 : 15.0;
                final innerW = (cardW - hPad * 2).clamp(160.0, 382.0);
                final textScaler = MediaQuery.textScalerOf(ctx);
                final textDirection = Directionality.of(ctx);

                final hasTrend = onShowTrend != null;
                final hasPassport = onOpenPassport != null;
                final btnMeasureStyle = DefaultTextStyle.of(ctx).style.merge(
                  const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                );
                bool stackActions = false;
                if (hasTrend && hasPassport) {
                  double measure(String s) {
                    final tp = TextPainter(
                      text: TextSpan(text: s, style: btnMeasureStyle),
                      maxLines: 1,
                      textDirection: textDirection,
                      textScaler: textScaler,
                    )..layout();
                    return tp.width;
                  }

                  final maxBtnTextW = (innerW - 8) / 2 - 16;
                  stackActions = measure('Показать тренд') > maxBtnTextW ||
                      measure('Карточка объекта') > maxBtnTextW;
                }

                return SingleChildScrollView(
                  primary: false,
                  padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Заголовок + подзаголовок + кнопка закрытия × ──
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  unit.label,
                                  softWrap: true,
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: -0.25,
                                    height: 1.18,
                                  ),
                                ),
                                if (!isNarrowCard) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    '${unit.kindSubtitle} · ${unit.stateLabel}',
                                    softWrap: true,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: mutedText,
                                      height: 1.25,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _DarkGlassCloseButton(onTap: onClose),
                        ],
                      ),
                      if (isNarrowCard) ...[
                        const SizedBox(height: 3),
                        Text(
                          '${unit.kindSubtitle} · ${unit.stateLabel}',
                          softWrap: true,
                          style: const TextStyle(
                            fontSize: 12,
                            color: mutedText,
                            height: 1.25,
                          ),
                        ),
                      ],

                      // ── Статус-пилюля причины аварии / режима ──
                      if (isFault || isWarning || unit.state == 'running') ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(
                                alpha: isFault ? 0.22 : 0.16,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: statusColor.withValues(
                                  alpha: isFault ? 0.42 : 0.34,
                                ),
                                width: 0.9,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6.5,
                                  height: 6.5,
                                  decoration: BoxDecoration(
                                    color: statusColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    isFault
                                        ? (alertReason.isNotEmpty
                                            ? '${unit.isFault ? 'Аварийная остановка' : 'Авария'} — $alertReason'
                                            : 'Аварийная остановка')
                                        : (isWarning
                                            ? (alertReason.isNotEmpty
                                                ? 'Внимание — $alertReason'
                                                : unit.stateLabel)
                                            : 'В работе · параметры в норме'),
                                    softWrap: true,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      height: 1.2,
                                      color: isFault
                                          ? const Color(0xFFFCA5A5)
                                          : (isWarning
                                              ? const Color(0xFFFDE047)
                                              : const Color(0xFF5EEAD4)),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 10),

                      // ── 3 главных живых показателя в тёмных рамках ──
                      _buildMetricCells(
                        context: ctx,
                        availableWidth: innerW,
                        isNarrowCard: isNarrowCard,
                        isFault: isFault,
                        isWarning: isWarning,
                      ),

                      const SizedBox(height: 10),
                      Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      const SizedBox(height: 9),

                      // ── Паспортная сетка 2×2 (всегда отображается аккуратно) ──
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _DarkInfoPair(
                              label: 'Инвентарный №',
                              value: fallbackInventoryNumber(unit),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _DarkInfoPair(
                              label: 'Наработка',
                              value: TelemetryFormat.hoursRu(unit.operatingHours),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _DarkInfoPair(
                              label: 'Последнее ТО',
                              value: formatDateRu(unit.lastMaintenanceAt),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _DarkInfoPair(
                              label: 'Следующее ТО',
                              value: unit.nextMaintenanceHoursLeft != null
                                  ? 'через ${unit.nextMaintenanceHoursLeft} ч'
                                  : formatDateRu(unit.nextInspectionAt),
                            ),
                          ),
                        ],
                      ),

                      if (hasTrend || hasPassport) ...[
                        const SizedBox(height: 11),
                        // ── Две кнопки действий: «Показать тренд» и «Карточка объекта» ──
                        if (stackActions)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (hasTrend)
                                _DarkActionButton(
                                  key: ValueKey('twin_popover_trend_${unit.nodeKey}'),
                                  label: 'Показать тренд',
                                  primary: !hasPassport,
                                  onTap: onShowTrend!,
                                ),
                              if (hasTrend && hasPassport)
                                const SizedBox(height: 8),
                              if (hasPassport)
                                _DarkActionButton(
                                  key: ValueKey('twin_popover_passport_${unit.nodeKey}'),
                                  label: 'Карточка объекта',
                                  primary: true,
                                  onTap: onOpenPassport!,
                                ),
                            ],
                          )
                        else
                          Row(
                            children: [
                              if (hasTrend)
                                Expanded(
                                  child: _DarkActionButton(
                                    key: ValueKey('twin_popover_trend_${unit.nodeKey}'),
                                    label: 'Показать тренд',
                                    primary: !hasPassport,
                                    onTap: onShowTrend!,
                                  ),
                                ),
                              if (hasTrend && hasPassport)
                                const SizedBox(width: 8),
                              if (hasPassport)
                                Expanded(
                                  child: _DarkActionButton(
                                    key: ValueKey('twin_popover_passport_${unit.nodeKey}'),
                                    label: 'Карточка объекта',
                                    primary: true,
                                    onTap: onOpenPassport!,
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCells({
    required BuildContext context,
    required double availableWidth,
    required bool isNarrowCard,
    required bool isFault,
    required bool isWarning,
  }) {
    List<({String label, String value, bool alert, Color? valueColor})> cells;
    switch (unit.kind) {
      case 'boiler':
        cells = [
          (
            label: 'Нагрузка',
            value: unit.loadPct != null ? '${TelemetryFormat.numRu(unit.loadPct, decimals: 0)}%' : '—',
            alert: isFault,
            valueColor: isFault ? const Color(0xFFFF453A) : Colors.white,
          ),
          (
            label: 'Мощность',
            value: unit.powerGcalH != null
                ? '${TelemetryFormat.numRu(unit.powerGcalH, decimals: 1)} Гкал/ч'
                : '—',
            alert: isFault,
            valueColor: isFault ? const Color(0xFFFF453A) : Colors.white,
          ),
          (
            label: 'КПД',
            value: unit.efficiencyPct != null
                ? '${TelemetryFormat.numRu(unit.efficiencyPct, decimals: 1)}%'
                : '—',
            alert: isFault || (unit.efficiencyPct != null && unit.efficiencyPct! < 85),
            valueColor: (isFault || (unit.efficiencyPct != null && unit.efficiencyPct! < 85))
                ? const Color(0xFFFF453A)
                : const Color(0xFF34D399),
          ),
        ];
        break;
      case 'network_pump':
      case 'makeup_pump':
        cells = [
          (
            label: 'Частота ПЧ',
            value: unit.vfdHz != null ? '${TelemetryFormat.numRu(unit.vfdHz)} Гц' : '—',
            alert: isFault,
            valueColor: isFault ? const Color(0xFFFF453A) : const Color(0xFF5EEAD4),
          ),
          (
            label: 'Подача',
            value: unit.flowM3H != null ? '${TelemetryFormat.numRu(unit.flowM3H)} м³/ч' : '—',
            alert: isFault,
            valueColor: Colors.white,
          ),
          (
            label: 'Мощность',
            value: unit.powerKw != null ? '${TelemetryFormat.numRu(unit.powerKw)} кВт' : '—',
            alert: isFault,
            valueColor: Colors.white,
          ),
        ];
        break;
      case 'gas_unit':
        cells = [
          (
            label: 'Давление',
            value: unit.gasPressureKgf != null
                ? '${TelemetryFormat.numRu(unit.gasPressureKgf, decimals: 2)} кгс/см²'
                : '—',
            alert: isFault || isWarning,
            valueColor: const Color(0xFFFBBF24),
          ),
          (
            label: 'Расход',
            value: unit.gasFlowM3H != null ? '${TelemetryFormat.numRu(unit.gasFlowM3H)} м³/ч' : '—',
            alert: false,
            valueColor: Colors.white,
          ),
          (
            label: 'Клапан ГРУ',
            value: TelemetryFormat.valveLabel(unit.valveOpen),
            alert: unit.valveOpen == false,
            valueColor: unit.valveOpen == false
                ? const Color(0xFFFF453A)
                : const Color(0xFF34D399),
          ),
        ];
        break;
      case 'electrical_panel':
        cells = [
          (
            label: 'Ввод',
            value: TelemetryFormat.inputLabel(unit.inputSource),
            alert: unit.inputSource == 'off',
            valueColor: unit.inputSource == 'reserve_avr'
                ? const Color(0xFFFBBF24)
                : (unit.inputSource == 'off'
                    ? const Color(0xFFFF453A)
                    : const Color(0xFF34D399)),
          ),
          (
            label: 'Напряжение',
            value: unit.voltageV != null ? '${TelemetryFormat.numRu(unit.voltageV, decimals: 0)} В' : '—',
            alert: isFault,
            valueColor: Colors.white,
          ),
          (
            label: 'Нагрузка',
            value: unit.powerKw != null ? '${TelemetryFormat.numRu(unit.powerKw)} кВт' : '—',
            alert: false,
            valueColor: Colors.white,
          ),
        ];
        break;
      default:
        cells = [
          (
            label: 'Состояние',
            value: unit.stateLabel,
            alert: isFault,
            valueColor: isFault ? const Color(0xFFFF453A) : Colors.white,
          ),
        ];
    }

    const labelStyle = TextStyle(
      fontSize: 10.6,
      color: Color(0xFFCBD5E1),
      fontWeight: FontWeight.w500,
      height: 1.2,
    );
    final labelMeasureStyle = DefaultTextStyle.of(context).style.merge(labelStyle);
    final gap = isNarrowCard ? 6.0 : 8.0;
    final cellHPad = isNarrowCard ? 7.0 : 9.0;
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);

    bool fitsInSingleRow = true;
    if (cells.length >= 3) {
      final cellInnerW =
          (availableWidth - gap * (cells.length - 1)) / cells.length -
              cellHPad * 2 -
              4.0;
      for (final c in cells) {
        final tp = TextPainter(
          text: TextSpan(text: c.label, style: labelMeasureStyle),
          maxLines: 1,
          textDirection: textDirection,
          textScaler: textScaler,
        )..layout();
        if (tp.width > cellInnerW) {
          fitsInSingleRow = false;
          break;
        }
      }
    }

    Widget buildCell(
      ({String label, String value, bool alert, Color? valueColor}) cell,
    ) {
      return Container(
        padding: EdgeInsets.symmetric(horizontal: cellHPad, vertical: 7),
        decoration: BoxDecoration(
          color: cell.alert
              ? const Color(0xFF7F1D1D).withValues(alpha: 0.42)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: cell.alert
                ? const Color(0xFFEF4444).withValues(alpha: 0.78)
                : Colors.white.withValues(alpha: 0.16),
            width: 1.1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              cell.label,
              softWrap: true,
              style: labelStyle,
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                cell.value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: cell.valueColor ?? Colors.white,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!fitsInSingleRow && cells.length == 3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: buildCell(cells[0])),
                SizedBox(width: gap),
                Expanded(child: buildCell(cells[1])),
              ],
            ),
          ),
          SizedBox(height: gap),
          buildCell(cells[2]),
        ],
      );
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < cells.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(child: buildCell(cells[i])),
          ],
        ],
      ),
    );
  }
}

/// Поповер трубопровода (при клике прямо по трубе Подачи, Обратки, Газа или Подпитки).
class TwinPipePopoverCard extends StatelessWidget {
  final TwinPipeKind pipe;
  final BoilerTelemetryLatestModel latest;
  final VoidCallback onClose;
  final VoidCallback? onShowTrend;

  const TwinPipePopoverCard({
    super.key,
    required this.pipe,
    required this.latest,
    required this.onClose,
    this.onShowTrend,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = pipe.accentColor(context);

    final List<({String label, String value, String? sub})> cells;
    switch (pipe) {
      case TwinPipeKind.supply:
        final dev = (latest.supplyTempC != null && latest.supplyTempTargetC != null)
            ? latest.supplyTempC! - latest.supplyTempTargetC!
            : null;
        cells = [
          (
            label: 'Температура',
            value: latest.supplyTempC != null
                ? '${TelemetryFormat.numRu(latest.supplyTempC)}°C'
                : '—',
            sub: latest.supplyTempTargetC != null
                ? 'норма ${TelemetryFormat.numRu(latest.supplyTempTargetC)}°C'
                : (dev != null ? '${dev >= 0 ? '+' : ''}${TelemetryFormat.numRu(dev)}°C' : null),
          ),
          (
            label: 'Давление',
            value: latest.supplyPressureKgf != null
                ? '${TelemetryFormat.numRu(latest.supplyPressureKgf, decimals: 2)} кгс/см²'
                : '—',
            sub: null,
          ),
          (
            label: 'Расход',
            value: latest.supplyFlowTH != null
                ? '${TelemetryFormat.numRu(latest.supplyFlowTH)} т/ч'
                : '—',
            sub: null,
          ),
        ];
        break;
      case TwinPipeKind.returnPipe:
        cells = [
          (
            label: 'Температура',
            value: latest.returnTempC != null
                ? '${TelemetryFormat.numRu(latest.returnTempC)}°C'
                : '—',
            sub: latest.deltaTC != null ? 'ΔT ${TelemetryFormat.numRu(latest.deltaTC)}°C' : null,
          ),
          (
            label: 'Давление',
            value: latest.returnPressureKgf != null
                ? '${TelemetryFormat.numRu(latest.returnPressureKgf, decimals: 2)} кгс/см²'
                : '—',
            sub: latest.deltaPKgf != null
                ? 'ΔP ${TelemetryFormat.numRu(latest.deltaPKgf, decimals: 2)}'
                : null,
          ),
          (
            label: 'Расход',
            value: latest.returnFlowTH != null
                ? '${TelemetryFormat.numRu(latest.returnFlowTH)} т/ч'
                : '—',
            sub: latest.makeupFlowTH != null
                ? 'подп. ${TelemetryFormat.numRu(latest.makeupFlowTH)} т/ч'
                : null,
          ),
        ];
        break;
      case TwinPipeKind.gas:
        cells = [
          (
            label: 'Давление газа',
            value: latest.gasPressureKgf != null
                ? '${TelemetryFormat.numRu(latest.gasPressureKgf, decimals: 2)} кгс/см²'
                : '—',
            sub: null,
          ),
          (
            label: 'Расход газа',
            value: latest.gasFlowM3H != null
                ? '${TelemetryFormat.numRu(latest.gasFlowM3H)} м³/ч'
                : '—',
            sub: null,
          ),
          (
            label: 'Клапан ГРУ',
            value: TelemetryFormat.valveLabel(latest.gasValveOpen),
            sub: (latest.gasCh4Alarm || latest.gasCoAlarm) ? 'ТРЕВОГА газа!' : null,
          ),
        ];
        break;
      case TwinPipeKind.makeup:
        cells = [
          (
            label: 'Подпитка ΔG',
            value: latest.makeupFlowTH != null
                ? '${TelemetryFormat.numRu(latest.makeupFlowTH)} т/ч'
                : '—',
            sub: 'G под − G обр',
          ),
          (
            label: 'Подача / Обратка',
            value:
                '${TelemetryFormat.numRu(latest.supplyFlowTH, decimals: 0)} / ${TelemetryFormat.numRu(latest.returnFlowTH, decimals: 0)}',
            sub: 'т/ч',
          ),
        ];
        break;
    }

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final subInk = switch (pipe) {
      TwinPipeKind.supply =>
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B),
      TwinPipeKind.returnPipe =>
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4),
      TwinPipeKind.gas =>
        isDark ? const Color(0xFFFCD34D) : const Color(0xFF9A3412),
      TwinPipeKind.makeup =>
        isDark ? const Color(0xFF5EEAD4) : const Color(0xFF065F46),
    };
    final tileBg = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.56);
    final tileBorder = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.09);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 370),
      child: IosMapLiquidGlass(
        key: ValueKey('twin_pipe_popover_${pipe.name}'),
        borderRadius: BorderRadius.circular(18),
        tint: accent,
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final cardW = constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : 360.0;
            final isNarrowCard = cardW < 330;
            final hPad = isNarrowCard ? 12.0 : 14.0;
            final innerW = (cardW - hPad * 2).clamp(160.0, 370.0);
            final textScaler = MediaQuery.textScalerOf(ctx);
            final textDirection = Directionality.of(ctx);
            final baseStyle = DefaultTextStyle.of(ctx).style;

            final labelStyle = baseStyle.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: labelInk,
            );
            final valueStyle = baseStyle.copyWith(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              height: 1.2,
              color: titleInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            );
            final subStyle = baseStyle.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.25,
              color: subInk,
              fontFeatures: const [FontFeature.tabularFigures()],
            );

            double measureWidth(String text, TextStyle style) {
              final tp = TextPainter(
                text: TextSpan(text: text, style: style),
                maxLines: 1,
                textDirection: textDirection,
                textScaler: textScaler,
              )..layout();
              return tp.width;
            }

            const gap = 6.0;
            const cellHPad = 8.0;
            final colInnerW =
                (innerW - gap * (cells.length - 1)) / cells.length -
                    cellHPad * 2 -
                    2.0;
            bool fitsHorizontal = true;
            for (final c in cells) {
              if (measureWidth(c.label, labelStyle) > colInnerW ||
                  measureWidth(c.value, valueStyle) > colInnerW ||
                  (c.sub != null &&
                      measureWidth(c.sub!, subStyle) > colInnerW)) {
                fitsHorizontal = false;
                break;
              }
            }

            Widget buildStackedRow(
              ({String label, String value, String? sub}) cell,
            ) {
              final rowInnerW = innerW - 22;
              final pairFitsOneLine = measureWidth(cell.label, labelStyle) +
                      10 +
                      measureWidth(cell.value, valueStyle) <=
                  rowInnerW;
              return Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: tileBg,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: tileBorder, width: 0.9),
                ),
                child: pairFitsOneLine
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  cell.label,
                                  softWrap: true,
                                  style: labelStyle,
                                ),
                                if (cell.sub != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    cell.sub!,
                                    softWrap: true,
                                    style: subStyle,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            cell.value,
                            style: valueStyle,
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            cell.label,
                            softWrap: true,
                            style: labelStyle,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            cell.value,
                            softWrap: true,
                            style: valueStyle,
                          ),
                          if (cell.sub != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              cell.sub!,
                              softWrap: true,
                              style: subStyle,
                            ),
                          ],
                        ],
                      ),
              );
            }

            Widget buildHorizontalCell(
              ({String label, String value, String? sub}) cell,
            ) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: cellHPad,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: tileBg,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: tileBorder, width: 0.9),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      cell.label,
                      softWrap: true,
                      style: labelStyle,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      cell.value,
                      softWrap: true,
                      style: valueStyle,
                    ),
                    if (cell.sub != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        cell.sub!,
                        softWrap: true,
                        style: subStyle,
                      ),
                    ],
                  ],
                ),
              );
            }

            return SingleChildScrollView(
              primary: false,
              padding: EdgeInsets.fromLTRB(hPad, 11, hPad, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration:
                            BoxDecoration(color: accent, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          pipe.title,
                          softWrap: true,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            color: titleInk,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _GlassCloseButton(onTap: onClose),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (fitsHorizontal)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (int i = 0; i < cells.length; i++) ...[
                            if (i > 0) const SizedBox(width: gap),
                            Expanded(child: buildHorizontalCell(cells[i])),
                          ],
                        ],
                      ),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < cells.length; i++) ...[
                          if (i > 0) const SizedBox(height: 6),
                          buildStackedRow(cells[i]),
                        ],
                      ],
                    ),
                  if (onShowTrend != null) ...[
                    const SizedBox(height: 10),
                    _GlassActionButton(
                      key: ValueKey('twin_pipe_trend_${pipe.name}'),
                      icon: Icons.show_chart_rounded,
                      label: 'Показать тренд контура',
                      primary: false,
                      color: accent,
                      onTap: onShowTrend!,
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DarkInfoPair extends StatelessWidget {
  final String label;
  final String value;

  const _DarkInfoPair({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          softWrap: true,
          style: const TextStyle(
            fontSize: 11.5,
            color: Color(0xFFCBD5E1),
            fontWeight: FontWeight.w500,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          softWrap: true,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            height: 1.2,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _DarkGlassCloseButton extends StatelessWidget {
  final VoidCallback onTap;

  const _DarkGlassCloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Закрыть',
      child: Semantics(
        button: true,
        label: 'Закрыть',
        child: Material(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: const SizedBox(
              width: 30,
              height: 30,
              child: Icon(Icons.close_rounded, size: 17, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class _DarkActionButton extends StatelessWidget {
  final String label;
  final bool primary;
  final VoidCallback onTap;

  const _DarkActionButton({
    super.key,
    required this.label,
    required this.primary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: primary
                    ? const Color(0xFF0E7169)
                    : Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: primary
                      ? const Color(0xFF2DD4BF).withValues(alpha: 0.45)
                      : Colors.white.withValues(alpha: 0.28),
                  width: 1.0,
                ),
              ),
              child: Text(
                label,
                softWrap: true,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  height: 1.2,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassCloseButton extends StatelessWidget {
  final VoidCallback onTap;

  const _GlassCloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    return Tooltip(
      message: 'Закрыть',
      child: Semantics(
        button: true,
        label: 'Закрыть',
        child: Material(
          color: ink.withValues(alpha: isDark ? 0.14 : 0.09),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: SizedBox(
              width: 28,
              height: 28,
              child: Icon(Icons.close_rounded, size: 16, color: ink),
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool primary;
  final Color color;
  final VoidCallback onTap;

  const _GlassActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.primary,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 38),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: primary
                    ? color
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.white.withValues(alpha: 0.62)),
                borderRadius: BorderRadius.circular(12),
                border: primary
                    ? null
                    : Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.22)
                            : Colors.black.withValues(alpha: 0.14),
                        width: 0.9,
                      ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: primary ? Colors.white : ink,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      softWrap: true,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: primary ? Colors.white : ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
