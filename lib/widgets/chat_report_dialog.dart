import 'package:flutter/material.dart';
import '../utils/app_theme.dart';

/// Диалог отправки жалобы на сообщение в чате инцидента администратору УК
/// (App Store Review Guideline 1.2 — модерация пользовательского контента).
Future<String?> showChatReportDialog(
  BuildContext context, {
  required String authorName,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _ChatReportDialog(authorName: authorName),
  );
}

class _ChatReportDialog extends StatefulWidget {
  final String authorName;

  const _ChatReportDialog({required this.authorName});

  @override
  State<_ChatReportDialog> createState() => _ChatReportDialogState();
}

class _ChatReportDialogState extends State<_ChatReportDialog> {
  static const _presets = <String>[
    'Некорректный тон или оскорбления',
    'Спам или нерелевантное сообщение',
    'Разглашение персональных данных',
    'Недостоверная информация по заявке',
  ];

  final TextEditingController _reasonCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  String? _selectedPreset;
  String? _errorText;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
    final flagBg =
        isDark ? const Color(0xFF3F181B) : const Color(0xFFFEE2E2);
    final flagInk =
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
    final chipIdleBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final chipIdleBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final chipSelectedBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final focusBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final errorInk =
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B);
    final cancelBg =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final cancelBorder =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final cancelFg =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    const submitBg = Color(0xFFB91C1C);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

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

    final submitBtn = FilledButton(
      key: const ValueKey('chat_report_submit_btn'),
      style: FilledButton.styleFrom(
        backgroundColor: submitBg,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
      ),
      onPressed: () {
        final text = _reasonCtrl.text.trim();
        if (text.length < 2) {
          setState(() {
            _errorText = 'Укажите причину жалобы (минимум 2 символа)';
          });
          return;
        }
        Navigator.pop(context, text);
      },
      child: const Text(
        'Отправить жалобу',
        softWrap: true,
        textAlign: TextAlign.center,
      ),
    );

    return Dialog(
      key: const ValueKey('chat_report_dialog'),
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
          maxWidth: 460,
          maxHeight: media.size.height * 0.90,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                isNarrow ? 14 : 20,
                isNarrow ? 12 : 18,
                isNarrow ? 14 : 20,
                12,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: flagBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.flag_outlined,
                      color: flagInk,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Пожаловаться администратору',
                      softWrap: true,
                      style: (theme.textTheme.titleMedium ?? baseBody).copyWith(
                        fontSize: isNarrow ? 16.5 : 18,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: titleInk,
                      ),
                    ),
                  ),
                ],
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
                    12,
                    isNarrow ? 16 : 22,
                    14,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Жалоба на сообщение пользователя «${widget.authorName}» будет передана администратору вашей организации для проверки.',
                        softWrap: true,
                        style: baseBody.copyWith(
                          fontSize: 13,
                          color: bodyInk,
                          height: 1.38,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final preset in _presets)
                            Builder(
                              builder: (_) {
                                final isSelected = _selectedPreset == preset;
                                final fg = isSelected ? Colors.white : titleInk;
                                return ChoiceChip(
                                  showCheckmark: false,
                                  padding: EdgeInsets.zero,
                                  labelPadding: EdgeInsets.zero,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  backgroundColor: chipIdleBg,
                                  selectedColor: chipSelectedBg,
                                  side: BorderSide(
                                    color: isSelected
                                        ? chipSelectedBg
                                        : chipIdleBorder,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  label: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (isSelected) ...[
                                          const Padding(
                                            padding: EdgeInsets.only(top: 1),
                                            child: Icon(
                                              Icons.check_rounded,
                                              size: 15,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                        ],
                                        Flexible(
                                          child: DefaultTextStyle(
                                            style: baseBody.copyWith(
                                              fontSize: 12.5,
                                              fontWeight: isSelected
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                              height: 1.3,
                                              color: fg,
                                            ),
                                            softWrap: true,
                                            child: Text(preset, softWrap: true),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  selected: isSelected,
                                  onSelected: (selected) {
                                    setState(() {
                                      _selectedPreset =
                                          selected ? preset : null;
                                      if (selected) {
                                        _reasonCtrl.text = preset;
                                        _errorText = null;
                                      }
                                    });
                                  },
                                );
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Причина жалобы',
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
                        key: const ValueKey('chat_report_reason_field'),
                        controller: _reasonCtrl,
                        maxLines: 3,
                        maxLength: 500,
                        style: baseBody.copyWith(
                          fontSize: 14,
                          height: 1.35,
                          color: titleInk,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Опишите нарушение...',
                          hintMaxLines: 2,
                          hintStyle: baseBody.copyWith(
                            fontSize: 13.5,
                            height: 1.35,
                            color: hintInk,
                          ),
                          errorText: _errorText,
                          errorMaxLines: 3,
                          errorStyle: baseBody.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: errorInk,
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
                        onChanged: (_) {
                          if (_errorText != null) {
                            setState(() => _errorText = null);
                          }
                        },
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
                  final stackActions = constraints.maxWidth < 310 * textScale;
                  if (stackActions) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        cancelBtn,
                        const SizedBox(height: 6),
                        submitBtn,
                      ],
                    );
                  }
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      cancelBtn,
                      const SizedBox(width: 10),
                      submitBtn,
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
