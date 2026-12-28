import 'package:flutter/material.dart';
import '../utils/app_theme.dart';

/// Диалог явного согласия перед первой передачей спорных адресов
/// во внешний сервис ИИ (LLM) или DaData (App Store Review Guideline 5.1.2(i)).
///
/// Возвращает `true` только если пользователь нажал «Разрешить».
/// При нажатии «Отказаться» или закрытии диалога возвращает `false` —
/// при этом базовое локальное сопоставление адресов продолжает работать без ограничений.
Future<bool> showAiDataConsentDialog(
  BuildContext context, {
  required String provider,
  required String endpointDisplay,
  String? modelName,
}) async {
  final isLlm = provider == 'llm';
  final providerTitle = isLlm ? 'внешней нейросети (LLM)' : 'сервису DaData';
  final destinationLabel = isLlm
      ? (endpointDisplay.trim().isNotEmpty
          ? endpointDisplay.trim()
          : 'Сервер нейросети вашей организации')
      : 'DaData API (cleaner.dadata.ru / suggestions.dadata.ru)';

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _AiDataConsentDialog(
      isLlm: isLlm,
      providerTitle: providerTitle,
      destinationText: isLlm && modelName != null && modelName.trim().isNotEmpty
          ? '$destinationLabel (модель: ${modelName.trim()})'
          : destinationLabel,
    ),
  );
  return result == true;
}

class _AiDataConsentDialog extends StatefulWidget {
  final bool isLlm;
  final String providerTitle;
  final String destinationText;

  const _AiDataConsentDialog({
    required this.isLlm,
    required this.providerTitle,
    required this.destinationText,
  });

  @override
  State<_AiDataConsentDialog> createState() => _AiDataConsentDialogState();
}

class _AiDataConsentDialogState extends State<_AiDataConsentDialog> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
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
    final accentInk =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final badgeBg =
        isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE);
    final noticeBg =
        isDark ? const Color(0xFF16263E) : const Color(0xFFEFF6FF);
    final noticeBorder =
        isDark ? const Color(0xFF3B82F6) : const Color(0xFF60A5FA);
    final noticeInk =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
    final declineBg =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final declineBorder =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final declineFg =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final allowBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final declineBtn = OutlinedButton(
      key: const ValueKey('ai_consent_decline_btn'),
      onPressed: () => Navigator.pop(context, false),
      style: OutlinedButton.styleFrom(
        backgroundColor: declineBg,
        foregroundColor: declineFg,
        side: BorderSide(color: declineBorder, width: 1.2),
        minimumSize: const Size(0, 46),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
      ),
      child: const Text('Отказаться', softWrap: true),
    );

    final allowBtn = FilledButton(
      key: const ValueKey('ai_consent_allow_btn'),
      onPressed: () => Navigator.pop(context, true),
      style: FilledButton.styleFrom(
        backgroundColor: allowBg,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      ),
      child: const Text('Разрешить', softWrap: true),
    );

    return Dialog(
      key: const ValueKey('ai_data_consent_dialog'),
      backgroundColor: dialogBg,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 24,
        vertical: isNarrow ? 14 : 24,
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
                isNarrow ? 14 : 18,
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
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.privacy_tip_outlined,
                      color: accentInk,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.isLlm
                          ? 'Согласие на передачу адресов в ИИ'
                          : 'Согласие на передачу адресов в DaData',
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
                        'Перед первой отправкой спорных адресов ${widget.providerTitle} подтвердите передачу данных:',
                        softWrap: true,
                        style: baseBody.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: titleInk,
                          height: 1.38,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ConsentInfoItem(
                        icon: Icons.text_snippet_outlined,
                        title: 'Какие данные передаются',
                        body:
                            'Только текст спорных адресов и список вариантов для сверки. Пароли, ФИО сотрудников, лицевые счета, платёжные реквизиты и прочие персональные данные не передаются.',
                        accent: accentInk,
                        titleColor: titleInk,
                        bodyColor: bodyInk,
                      ),
                      const SizedBox(height: 10),
                      _ConsentInfoItem(
                        icon: Icons.cloud_upload_outlined,
                        title: 'Кому передаются',
                        body: widget.destinationText,
                        accent: accentInk,
                        titleColor: titleInk,
                        bodyColor: bodyInk,
                      ),
                      const SizedBox(height: 10),
                      _ConsentInfoItem(
                        icon: Icons.auto_fix_high_rounded,
                        title: 'Цель передачи',
                        body:
                            'Помощь в сопоставлении спорных и нестандартных адресов из загружаемых таблиц.',
                        accent: accentInk,
                        titleColor: titleInk,
                        bodyColor: bodyInk,
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(isNarrow ? 10 : 12),
                        decoration: BoxDecoration(
                          color: noticeBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: noticeBorder),
                        ),
                        child: Text(
                          'Вы можете отказаться — локальная сверка адресов и выгрузка Excel продолжат работать в полном объёме. Согласие можно отозвать в любой момент в меню «Настройки и словарь».',
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: noticeInk,
                            height: 1.38,
                          ),
                        ),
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
                12,
                isNarrow ? 14 : 20,
                isNarrow ? 14 : 16,
              ),
              child: LayoutBuilder(
                builder: (btnCtx, constraints) {
                  final stackActions = constraints.maxWidth < 300 * textScale;
                  if (stackActions) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        declineBtn,
                        const SizedBox(height: 8),
                        allowBtn,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: declineBtn),
                      const SizedBox(width: 10),
                      Expanded(child: allowBtn),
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

class _ConsentInfoItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Color accent;
  final Color titleColor;
  final Color bodyColor;

  const _ConsentInfoItem({
    required this.icon,
    required this.title,
    required this.body,
    required this.accent,
    required this.titleColor,
    required this.bodyColor,
  });

  @override
  Widget build(BuildContext context) {
    final baseBody = Theme.of(context).textTheme.bodyMedium ?? const TextStyle();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 18, color: accent),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                softWrap: true,
                style: baseBody.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                body,
                softWrap: true,
                style: baseBody.copyWith(
                  fontSize: 13,
                  height: 1.38,
                  color: bodyColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
