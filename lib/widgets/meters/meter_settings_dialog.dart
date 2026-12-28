/// Диалог настроек модуля приборов учёта (`GET/PUT /api/v1/meters/settings`).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/meter_models.dart';
import '../../providers/meter_providers.dart';
import '../../services/meter_service.dart';
import '../../utils/meter_number.dart';
import '../../utils/realtime_screen_mixin.dart';
import '../live_conflict_guard.dart';
import 'meter_help_sheet.dart';

Future<MeterSettingsModel?> showMeterSettingsDialog(BuildContext context) {
  return showDialog<MeterSettingsModel>(
    context: context,
    builder: (_) => const _MeterSettingsDialog(),
  );
}

class _MeterSettingsDialog extends ConsumerStatefulWidget {
  const _MeterSettingsDialog();

  @override
  ConsumerState<_MeterSettingsDialog> createState() =>
      _MeterSettingsDialogState();
}

class _MeterSettingsDialogState extends ConsumerState<_MeterSettingsDialog>
    with RealtimeScreenMixin<_MeterSettingsDialog> {
  int _request = 0;
  bool _refreshing = false;
  late final LiveConflictController _conflict;
  final _scrollCtrl = ScrollController();
  final _warnDaysCtrl = TextEditingController(text: '60');
  final _spikeMultCtrl = TextEditingController(text: '3');
  final _historyMonthsCtrl = TextEditingController(text: '6');
  final _winStartCtrl = TextEditingController(text: '15');
  final _winEndCtrl = TextEditingController(text: '25');
  final Map<String, TextEditingController> _absLimitCtrls = {
    'cold_water': TextEditingController(text: '100'),
    'hot_water': TextEditingController(text: '100'),
    'electricity': TextEditingController(text: '2000'),
    'gas': TextEditingController(text: '500'),
    'heat': TextEditingController(text: '10'),
    'wastewater': TextEditingController(text: '100'),
  };

  bool _residentEnabled = true;
  bool _blockExpired = false;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _conflict = LiveConflictController(
      entityType: 'meter_settings',
      entityId: 0,
      detectChanges: true,
      readCurrentValues: () => {
        for (final entry in _editors.entries) entry.key: entry.value.text.trim(),
        'resident_submission_enabled': _residentEnabled,
        'block_resident_on_expired_verification': _blockExpired,
      },
      onCleanPatch: (patch) {
        for (final entry in _editors.entries) {
          if (patch.containsKey(entry.key)) entry.value.text = patch[entry.key].toString();
        }
        _residentEnabled = patch['resident_submission_enabled'] ?? _residentEnabled;
        _blockExpired = patch['block_resident_on_expired_verification'] ?? _blockExpired;
      },
    )..addListener(() { if (mounted) setState(() {}); });
    _conflict.resetDirty();
    subscribeRealtime(
      const {'meter_settings'},
      readsFromServer: true,
      onEvents: (_) => _load(),
    );
    _load();
  }

  Map<String, TextEditingController> get _editors => {
    'verification_warn_days': _warnDaysCtrl,
    'spike_multiplier': _spikeMultCtrl,
    'spike_history_months': _historyMonthsCtrl,
    'resident_window_start_day': _winStartCtrl,
    'resident_window_end_day': _winEndCtrl,
    ..._absLimitCtrls,
  };

  @override
  void dispose() {
    _scrollCtrl.dispose();
    _conflict.dispose();
    _warnDaysCtrl.dispose();
    _spikeMultCtrl.dispose();
    _historyMonthsCtrl.dispose();
    _winStartCtrl.dispose();
    _winEndCtrl.dispose();
    for (final c in _absLimitCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _refreshing = true);
    try {
      final settings = await ref.read(meterServiceProvider).getSettings();
      if (!mounted || request != _request) return;
      _conflict.applySnapshot({
        'verification_warn_days': settings.verificationWarnDays.toString(),
        'spike_multiplier': settings.spikeMultiplier,
        'spike_history_months': settings.spikeHistoryMonths.toString(),
        'resident_window_start_day': settings.residentWindowStartDay.toString(),
        'resident_window_end_day': settings.residentWindowEndDay.toString(),
        'resident_submission_enabled': settings.residentSubmissionEnabled,
        'block_resident_on_expired_verification': settings.blockResidentOnExpiredVerification,
        ...settings.absLimits,
      }, version: settings.updatedAt);
      _error = null;
    } catch (e) {
      if (mounted && request == _request) _error = extractMeterError(e).message;
    } finally {
      if (mounted && request == _request) {
        setState(() {
          _refreshing = false;
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_refreshing || _conflict.hasWarning) return;
    final warnDays = int.tryParse(_warnDaysCtrl.text.trim());
    final spike = MeterNumber.tryParse(_spikeMultCtrl.text, maxFrac: 2);
    final hist = int.tryParse(_historyMonthsCtrl.text.trim());
    final startDay = int.tryParse(_winStartCtrl.text.trim());
    final endDay = int.tryParse(_winEndCtrl.text.trim());

    if (warnDays == null || warnDays < 1 || warnDays > 365) {
      setState(() => _error = 'Порог поверки: от 1 до 365 дней');
      return;
    }
    if (spike == null || !spike.isPositive) {
      setState(() => _error = 'Множитель скачка должен быть > 0');
      return;
    }
    if (hist == null || hist < 1 || hist > 24) {
      setState(() => _error = 'Глубина истории: от 1 до 24 мес.');
      return;
    }
    if (startDay == null ||
        endDay == null ||
        startDay < 1 ||
        startDay > 31 ||
        endDay < 1 ||
        endDay > 31) {
      setState(() => _error = 'Окно передачи жильцом: числа от 1 до 31');
      return;
    }

    final absLimitsPayload = <String, String>{};
    for (final entry in _absLimitCtrls.entries) {
      final parsed = MeterNumber.tryParse(entry.value.text);
      if (parsed == null || !parsed.isPositive) {
        setState(
          () => _error =
              'Предельный расход (${MeterUiHelper.resourceShortLabel(entry.key)}) должен быть > 0',
        );
        return;
      }
      absLimitsPayload[entry.key] = parsed.toApiString();
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final updated = await ref.read(meterServiceProvider).updateSettings({
        'verification_warn_days': warnDays,
        'spike_multiplier': spike.toApiString(),
        'spike_history_months': hist,
        'abs_limits': absLimitsPayload,
        'resident_window_start_day': startDay,
        'resident_window_end_day': endDay,
        'resident_submission_enabled': _residentEnabled,
        'block_resident_on_expired_verification': _blockExpired,
      }, ifUnmodifiedSince: _conflict.baseVersion);
      if (mounted) Navigator.of(context).pop(updated);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = extractMeterError(e).message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isCompact = screenWidth < 460;
    final stackActions = isCompact && textScale > 1.15;

    final titleInk = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final hintInk = isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final sectionBg =
        isDark ? const Color(0xFF23293A) : const Color(0xFFF4F6FA);
    final sectionBorder =
        isDark ? const Color(0xFF3B4660) : const Color(0xFFCBD5E1);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final accentInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF005FCC);
    final errorBg = isDark ? const Color(0xFF3B1A20) : const Color(0xFFFEF2F2);
    final errorBorder =
        isDark ? const Color(0xFF9F2D3A) : const Color(0xFFFCA5A5);
    final errorInk = isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? const TextStyle();
    final fieldLabelStyle = baseLabel.copyWith(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      height: 1.28,
      color: titleInk,
    );
    final fieldValueStyle = baseBody.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      height: 1.3,
      color: titleInk,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final hintStyle = baseBody.copyWith(
      fontSize: 13,
      height: 1.4,
      color: hintInk,
    );
    final sectionTitleStyle = (theme.textTheme.titleSmall ?? baseLabel).copyWith(
      fontSize: 14.5,
      fontWeight: FontWeight.w700,
      height: 1.3,
      color: titleInk,
    );
    final switchTitleStyle = baseLabel.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: titleInk,
    );

    Widget buildLabeledField({
      required String label,
      required TextEditingController controller,
      required TextInputType keyboardType,
      String? helper,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Text(
              label,
              softWrap: true,
              style: fieldLabelStyle,
            ),
          ),
          const SizedBox(height: 6),
          Semantics(
            label: label,
            child: TextField(
              controller: controller,
              keyboardType: keyboardType,
              style: fieldValueStyle,
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: fieldFill,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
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
                  borderSide: BorderSide(color: accentInk, width: 1.6),
                ),
              ),
            ),
          ),
          if (helper != null) ...[
            const SizedBox(height: 6),
            Text(helper, softWrap: true, style: hintStyle),
          ],
        ],
      );
    }

    Widget buildFieldPair({
      required bool stack,
      required Widget first,
      required Widget second,
    }) {
      if (stack) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            first,
            const SizedBox(height: 10),
            second,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 10),
          Expanded(child: second),
        ],
      );
    }

    Widget buildSwitchCard({
      required bool compactSwitch,
      required bool value,
      required ValueChanged<bool> onChanged,
      required String title,
      required String subtitle,
    }) {
      final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: sectionBorder),
      );
      if (!compactSwitch) {
        return Material(
          color: sectionBg,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile(
            value: value,
            onChanged: onChanged,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 6,
            ),
            title: Text(title, softWrap: true, style: switchTitleStyle),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(subtitle, softWrap: true, style: hintStyle),
            ),
          ),
        );
      }
      return Semantics(
        container: true,
        toggled: value,
        enabled: true,
        child: Material(
          color: sectionBg,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onChanged(!value),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          softWrap: true,
                          style: switchTitleStyle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ExcludeSemantics(
                        child: Switch(
                          value: value,
                          onChanged: onChanged,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(subtitle, softWrap: true, style: hintStyle),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final cancelButton = TextButton(
      onPressed: _saving ? null : () => Navigator.of(context).pop(),
      style: TextButton.styleFrom(
        foregroundColor: accentInk,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: isCompact ? BorderSide(color: sectionBorder) : BorderSide.none,
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: const Text('Отмена'),
    );

    final saveButton = FilledButton(
      onPressed: (_loading || _saving || _refreshing || _conflict.hasWarning)
          ? null
          : _save,
      style: FilledButton.styleFrom(
        backgroundColor: primaryBtnBg,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(_saving ? 'Сохранение…' : 'Сохранить'),
    );

    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 12 : 24,
        vertical: isCompact ? 14 : 24,
      ),
      titlePadding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 24,
        isCompact ? 16 : 20,
        isCompact ? 8 : 14,
        8,
      ),
      contentPadding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 24,
        4,
        isCompact ? 12 : 20,
        12,
      ),
      actionsPadding: EdgeInsets.fromLTRB(
        isCompact ? 16 : 24,
        0,
        isCompact ? 16 : 24,
        14,
      ),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              'Настройки приборов учёта',
              softWrap: true,
              style: (theme.textTheme.titleLarge ?? baseLabel).copyWith(
                fontSize: isCompact ? 18 : 20,
                fontWeight: FontWeight.w700,
                height: 1.24,
                color: titleInk,
              ),
            ),
          ),
          const SizedBox(width: 8),
          const MeterHelpButton(
            initialSection: MeterHelpSection.setup,
            compact: true,
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final contentWidth = constraints.maxWidth;
                  final stackPairs = contentWidth < 330 * textScale;
                  final compactSwitch = contentWidth < 340 * textScale;
                  return Scrollbar(
                    controller: _scrollCtrl,
                    thumbVisibility: isCompact,
                    child: SingleChildScrollView(
                      controller: _scrollCtrl,
                      padding: EdgeInsets.only(
                        top: 4,
                        right: isCompact ? 8 : 6,
                        bottom: 4,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LiveConflictBanner(
                            controller: _conflict,
                            entityLabel: 'Настройки ПУ',
                          ),
                          buildLabeledField(
                            label: 'Предупреждать о поверке за (дней)',
                            controller: _warnDaysCtrl,
                            keyboardType: TextInputType.number,
                            helper:
                                'По умолчанию 60 дней — за этот срок счётчик станет оранжевым и попадёт во вкладку «Поверка»',
                          ),
                          const SizedBox(height: 14),
                          buildFieldPair(
                            stack: stackPairs,
                            first: buildLabeledField(
                              label: 'Порог скачка (×)',
                              controller: _spikeMultCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                            ),
                            second: buildLabeledField(
                              label: 'История (мес.)',
                              controller: _historyMonthsCtrl,
                              keyboardType: TextInputType.number,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Если расход за месяц выше среднего за указанные месяцы более чем в N раз (напр. 3× за 6 мес.), появится жёлтое предупреждение',
                            softWrap: true,
                            style: hintStyle,
                          ),
                          const SizedBox(height: 16),
                          Divider(height: 1, color: sectionBorder),
                          const SizedBox(height: 14),
                          Text(
                            'Кабинет жильца (/jkh)',
                            softWrap: true,
                            style: sectionTitleStyle,
                          ),
                          const SizedBox(height: 10),
                          buildSwitchCard(
                            compactSwitch: compactSwitch,
                            value: _residentEnabled,
                            onChanged: (v) =>
                                setState(() => _residentEnabled = v),
                            title: 'Разрешить передачу показаний жильцам',
                            subtitle:
                                'Включает или временно приостанавливает приём показаний через сайт /jkh',
                          ),
                          const SizedBox(height: 12),
                          buildFieldPair(
                            stack: stackPairs,
                            first: buildLabeledField(
                              label: 'С числа месяца',
                              controller: _winStartCtrl,
                              keyboardType: TextInputType.number,
                            ),
                            second: buildLabeledField(
                              label: 'По число месяца',
                              controller: _winEndCtrl,
                              keyboardType: TextInputType.number,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Например: 15–25 (обычное окно), 25–5 (переход через конец месяца) или 1–31 (весь месяц)',
                            softWrap: true,
                            style: hintStyle,
                          ),
                          const SizedBox(height: 12),
                          buildSwitchCard(
                            compactSwitch: compactSwitch,
                            value: _blockExpired,
                            onChanged: (v) =>
                                setState(() => _blockExpired = v),
                            title: 'Блокировать при просроченной поверке',
                            subtitle:
                                'Если включено, жилец не сможет сдать показания по просроченному счётчику и увидит просьбу обратиться в УК',
                          ),
                          const SizedBox(height: 12),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: sectionBorder),
                            ),
                            child: Theme(
                              data: theme.copyWith(
                                dividerColor: Colors.transparent,
                              ),
                              child: ExpansionTile(
                                tilePadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                childrenPadding: const EdgeInsets.fromLTRB(
                                  12,
                                  4,
                                  12,
                                  12,
                                ),
                                iconColor: titleInk,
                                collapsedIconColor: hintInk,
                                title: Text(
                                  'Пороги абсолютного расхода (ИПУ)',
                                  softWrap: true,
                                  style: switchTitleStyle,
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Верхняя граница расхода за месяц на одну квартиру, выше которой показывается предупреждение',
                                    softWrap: true,
                                    style: hintStyle,
                                  ),
                                ),
                                children: [
                                  for (final code
                                      in MeterUiHelper.resourceCodes)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: buildLabeledField(
                                        label:
                                            '${MeterUiHelper.resourceLabel(code)} (${MeterUiHelper.defaultUnitLabel(code)})',
                                        controller: _absLimitCtrls[code]!,
                                        keyboardType: const TextInputType
                                            .numberWithOptions(decimal: true),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: sectionBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: sectionBorder),
                            ),
                            child: Text(
                              'Кнопка «Сохранить» применит правила для всех сотрудников и кабинета жильца вашей организации',
                              softWrap: true,
                              style: hintStyle,
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: errorBg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: errorBorder),
                              ),
                              child: Text(
                                _error!,
                                softWrap: true,
                                style: baseBody.copyWith(
                                  color: errorInk,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  height: 1.38,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
      actions: [
        SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Divider(height: 1, color: sectionBorder),
              const SizedBox(height: 12),
              if (stackActions) ...[
                cancelButton,
                const SizedBox(height: 8),
                saveButton,
              ] else if (isCompact)
                Row(
                  children: [
                    Expanded(child: cancelButton),
                    const SizedBox(width: 8),
                    Expanded(child: saveButton),
                  ],
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    cancelButton,
                    const SizedBox(width: 10),
                    saveButton,
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
