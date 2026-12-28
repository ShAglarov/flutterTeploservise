import 'package:flutter/material.dart';

import '../../models/gis_pretrial_models.dart';
import '../../models/incident_models.dart';
import '../../utils/app_theme.dart';
import '../../utils/money_format.dart';

typedef GisPretrialConfirmation = ({DateTime date, String evidence});

/// Регистрируем уже состоявшееся событие, не отправляем ответ на портал.
Future<GisPretrialConfirmation?> showGisPretrialConfirmation(
  BuildContext context, {
  required bool delivered,
  required DateTime today,
  required IncidentResponse incident,
  required GisPretrialAccount account,
}) {
  final hash = incident.gisAnswerPretrialPdfSha256!;
  final shortHash = hash.length > 16
      ? '${hash.substring(0, 8)}…${hash.substring(hash.length - 8)}'
      : hash;
  return showDialog<GisPretrialConfirmation>(
    context: context,
    builder: (_) => _GisPretrialConfirmationDialog(
      delivered: delivered,
      today: today,
      incident: incident,
      account: account,
      shortHash: shortHash,
    ),
  );
}

class _GisPretrialConfirmationDialog extends StatefulWidget {
  final bool delivered;
  final DateTime today;
  final IncidentResponse incident;
  final GisPretrialAccount account;
  final String shortHash;

  const _GisPretrialConfirmationDialog({
    required this.delivered,
    required this.today,
    required this.incident,
    required this.account,
    required this.shortHash,
  });

  @override
  State<_GisPretrialConfirmationDialog> createState() =>
      _GisPretrialConfirmationDialogState();
}

class _GisPretrialConfirmationDialogState
    extends State<_GisPretrialConfirmationDialog> {
  final ScrollController _scrollCtrl = ScrollController();
  DateTime? _eventDate;
  var _evidence = '';

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.delivered ? 'вручения' : 'отправки';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = media.size.width < 420;

    final dialogBg =
        isDark ? AppTheme.effectiveDarkSurface : Colors.white;
    final dialogBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final dividerColor =
        isDark ? const Color(0xFF28324A) : const Color(0xFFE2E8F0);
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final bodyInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final hintInk =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final summaryBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final summaryBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final tagBg =
        isDark ? const Color(0xFF253047) : const Color(0xFFE2E8F0);
    final warnBg =
        isDark ? const Color(0xFF2E2212) : const Color(0xFFFFF7ED);
    final warnBorder =
        isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
    final warnInk =
        isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E);
    final dateBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFEFF6FF);
    final dateBorder =
        isDark ? const Color(0xFF3B82F6) : const Color(0xFF93C5FD);
    final dateInk =
        isDark ? const Color(0xFFBFDBFE) : const Color(0xFF0052B4);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final focusBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final cancelBg =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final cancelBorder =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final cancelFg =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final commitBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final disabledBg =
        isDark ? const Color(0xFF2D374B) : const Color(0xFFE2E8F0);
    final disabledFg =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final canCommit =
        _eventDate != null &&
        _evidence.runes.length >= 5 &&
        _evidence.runes.length <= 1000;

    final cancelBtn = OutlinedButton(
      onPressed: () => Navigator.pop(context),
      style: OutlinedButton.styleFrom(
        backgroundColor: cancelBg,
        foregroundColor: cancelFg,
        side: BorderSide(color: cancelBorder, width: 1.2),
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
      ),
      child: const Text(
        'Отмена',
        softWrap: true,
        textAlign: TextAlign.center,
      ),
    );

    final commitBtn = FilledButton(
      key: const ValueKey('gis_confirmation_commit'),
      style: FilledButton.styleFrom(
        backgroundColor: commitBg,
        foregroundColor: Colors.white,
        disabledBackgroundColor: disabledBg,
        disabledForegroundColor: disabledFg,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
      onPressed: !canCommit
          ? null
          : () => Navigator.pop(context, (
              date: _eventDate!,
              evidence: _evidence,
            )),
      child: const Text(
        'Зафиксировать',
        softWrap: true,
        textAlign: TextAlign.center,
      ),
    );

    return Dialog(
      backgroundColor: dialogBg,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 24,
        vertical: isNarrow ? 12 : 24,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: dialogBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 480,
          maxHeight: media.size.height * 0.90,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 14 : 20,
                isNarrow ? 10 : 18,
                isNarrow ? 14 : 20,
                isNarrow ? 10 : 12,
              ),
              child: Text(
                'Подтверждение $label',
                softWrap: true,
                style: (theme.textTheme.titleLarge ?? baseBody).copyWith(
                  fontSize: isNarrow ? 17.5 : 19,
                  fontWeight: FontWeight.w700,
                  height: 1.22,
                  color: titleInk,
                ),
              ),
            ),
            Divider(height: 1, color: dividerColor),
            Flexible(
              child: Scrollbar(
                controller: _scrollCtrl,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  padding: EdgeInsets.fromLTRB(
                    isNarrow ? 14 : 20,
                    isNarrow ? 10 : 12,
                    isNarrow ? 16 : 22,
                    14,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(isNarrow ? 10 : 12),
                        decoration: BoxDecoration(
                          color: summaryBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: summaryBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tagBg,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    'Л/С ${widget.account.accountNumber}',
                                    softWrap: true,
                                    style: baseBody.copyWith(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      height: 1.25,
                                      color: titleInk,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                                if (widget.incident.gisAnswerPretrialAmount !=
                                    null)
                                  Text(
                                    formatRub(
                                      widget.incident.gisAnswerPretrialAmount!,
                                    ),
                                    softWrap: true,
                                    style: baseBody.copyWith(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      height: 1.25,
                                      color: titleInk,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                            if (widget.incident.gisAppealNumber != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Обращение № ${widget.incident.gisAppealNumber}',
                                softWrap: true,
                                style: baseBody.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  height: 1.3,
                                  color: titleInk,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              'PDF · SHA-256 ${widget.shortHash}',
                              softWrap: true,
                              style: baseBody.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                height: 1.3,
                                color: bodyInk,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: isNarrow ? 8 : 10),
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(isNarrow ? 9 : 12),
                        decoration: BoxDecoration(
                          color: warnBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: warnBorder),
                        ),
                        child: Text(
                          widget.delivered
                              ? 'Укажите дату и документ, подтверждающий доставку именно этого уведомления адресату. Одного статуса «Исполнено» недостаточно.'
                              : 'Подтверждайте только фактическую отправку этого PDF адресату через ГИС ЖКХ. Выгрузка ZIP сама по себе отправку не подтверждает.',
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            height: 1.38,
                            color: warnInk,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          TextButton.icon(
                            key: const ValueKey('gis_confirmation_date'),
                            style: TextButton.styleFrom(
                              backgroundColor: dateBg,
                              foregroundColor: dateInk,
                              side: BorderSide(color: dateBorder),
                              minimumSize: const Size(0, 42),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              textStyle: baseLabel.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                height: 1.2,
                              ),
                            ),
                            icon: const Icon(Icons.event_outlined, size: 18),
                            label: Text(
                              _eventDate == null
                                  ? 'Дата $label'
                                  : formatDateRu(
                                      _eventDate!.toIso8601String(),
                                    ),
                              softWrap: true,
                            ),
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                helpText: 'Дата $label',
                                firstDate: DateTime(2014),
                                initialDate: _eventDate ?? widget.today,
                                lastDate: widget.today,
                              );
                              if (picked != null && mounted) {
                                setState(() => _eventDate = picked);
                              }
                            },
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              backgroundColor: summaryBg,
                              foregroundColor: dateInk,
                              side: BorderSide(color: summaryBorder),
                              minimumSize: const Size(0, 42),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              textStyle: baseLabel.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                height: 1.2,
                              ),
                            ),
                            onPressed: () =>
                                setState(() => _eventDate = widget.today),
                            child: const Text('Сегодня', softWrap: true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Основание',
                        softWrap: true,
                        style: baseBody.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: bodyInk,
                        ),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        key: const ValueKey('gis_confirmation_evidence'),
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 1000,
                        style: baseBody.copyWith(
                          fontSize: 14,
                          height: 1.35,
                          color: titleInk,
                        ),
                        decoration: InputDecoration(
                          hintText:
                              'Номер квитанции или реквизиты записи ГИС ЖКХ',
                          hintMaxLines: 2,
                          hintStyle: baseBody.copyWith(
                            fontSize: 13,
                            height: 1.35,
                            color: hintInk,
                          ),
                          helperText: 'От 5 символов',
                          helperStyle: baseBody.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: bodyInk,
                          ),
                          counterStyle: baseBody.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: bodyInk,
                          ),
                          isDense: true,
                          filled: true,
                          fillColor: fieldFill,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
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
                            borderSide: BorderSide(
                              color: focusBorder,
                              width: 1.5,
                            ),
                          ),
                        ),
                        onChanged: (text) =>
                            setState(() => _evidence = text.trim()),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: dividerColor),
            Padding(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 14 : 20,
                10,
                isNarrow ? 14 : 20,
                isNarrow ? 12 : 16,
              ),
              child: LayoutBuilder(
                builder: (btnCtx, constraints) {
                  final stackActions = constraints.maxWidth < 300 * textScale;
                  if (stackActions) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        cancelBtn,
                        const SizedBox(height: 6),
                        commitBtn,
                      ],
                    );
                  }
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      cancelBtn,
                      const SizedBox(width: 10),
                      commitBtn,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
