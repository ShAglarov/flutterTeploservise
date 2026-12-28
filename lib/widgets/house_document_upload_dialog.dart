import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../utils/app_theme.dart';
import 'ios_ui.dart';

/// Локальный fallback справочника типов документов (совпадает с backend DOCUMENT_TYPES).
const List<Map<String, String>> kDefaultHouseDocumentTypes = [
  {'code': 'commissioning', 'label': 'Ввод в эксплуатацию'},
  {'code': 'tech_passport', 'label': 'Технический паспорт'},
  {'code': 'permit', 'label': 'Разрешение на строительство'},
  {'code': 'cadastral', 'label': 'Кадастровый паспорт'},
  {'code': 'act', 'label': 'Акт'},
  {'code': 'contract', 'label': 'Договор'},
  {'code': 'other', 'label': 'Другой документ'},
];

/// Загружает справочник типов документов дома (GET /house-documents/types).
Future<List<Map<String, String>>> fetchHouseDocumentTypes(Dio dio) async {
  try {
    final resp = await dio.get('/house-documents/types');
    if (resp.data is List) {
      final parsed = (resp.data as List)
          .whereType<Map>()
          .map((e) => {
                'code': e['code']?.toString() ?? '',
                'label': e['label']?.toString() ?? '',
              })
          .where((e) => e['code']!.isNotEmpty)
          .toList();
      if (parsed.isNotEmpty) return parsed;
    }
  } catch (_) {}
  return kDefaultHouseDocumentTypes;
}

IconData _iconForDocumentType(String code) {
  return switch (code) {
    'commissioning' => Icons.verified_rounded,
    'tech_passport' => Icons.fact_check_rounded,
    'permit' => Icons.engineering_rounded,
    'cadastral' => Icons.map_rounded,
    'act' => Icons.assignment_turned_in_rounded,
    'contract' => Icons.handshake_rounded,
    _ => Icons.insert_drive_file_rounded,
  };
}

/// Диалог выбора типа, названия и описания перед загрузкой документа дома.
Future<Map<String, String>?> showHouseDocumentUploadDialog(
  BuildContext context,
  Dio dio, {
  required String initialTitle,
}) async {
  final types = await fetchHouseDocumentTypes(dio);
  if (!context.mounted) return null;

  return showDialog<Map<String, String>>(
    context: context,
    builder: (ctx) => _HouseDocumentUploadDialog(
      types: types,
      initialTitle: initialTitle,
    ),
  );
}

class _HouseDocumentUploadDialog extends StatefulWidget {
  final List<Map<String, String>> types;
  final String initialTitle;

  const _HouseDocumentUploadDialog({
    required this.types,
    required this.initialTitle,
  });

  @override
  State<_HouseDocumentUploadDialog> createState() =>
      _HouseDocumentUploadDialogState();
}

class _HouseDocumentUploadDialogState
    extends State<_HouseDocumentUploadDialog> {
  late String _selectedType = widget.types.first['code'] ?? 'other';
  late final TextEditingController _titleCtrl = TextEditingController(
    text: widget.initialTitle,
  );
  final TextEditingController _descCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleCtrl.text.trim();
    Navigator.pop(context, {
      'document_type': _selectedType,
      'title': title.isNotEmpty ? title : widget.initialTitle,
      'description': _descCtrl.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = media.size.width < 420;
    final hPad = isNarrow ? 12.0 : 16.0;

    final dialogBg =
        isDark ? AppTheme.effectiveDarkSurface : AppTheme.lightBackground;
    final dialogBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final dividerColor =
        isDark ? const Color(0xFF28324A) : const Color(0xFFE2E8F0);
    final cardBg =
        isDark ? AppTheme.tertiaryDarkBackground : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final hintInk =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final closeBg =
        isDark ? const Color(0xFF253047) : const Color(0xFFE2E8F0);
    final closeInk =
        isDark ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B);
    final headerIconBg =
        isDark ? const Color(0xFF4F46E5) : const Color(0xFF4338CA);

    // Высокий контраст выбранного и невыбранного типа документа в обеих темах
    final selBg =
        isDark ? const Color(0xFF2B2A5A) : const Color(0xFFEEF2FF);
    final selBorder =
        isDark ? const Color(0xFF818CF8) : const Color(0xFF4338CA);
    final selInk =
        isDark ? const Color(0xFFC7D2FE) : const Color(0xFF3730A3);
    final idleBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final idleBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);

    final fieldFill =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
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
    final uploadBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    InputDecoration fieldDecoration({
      required String hint,
      IconData? prefixIcon,
      Widget? suffixIcon,
      int hintMaxLines = 1,
    }) {
      final radius = BorderRadius.circular(12);
      return InputDecoration(
        hintText: hint,
        hintMaxLines: hintMaxLines,
        hintStyle: baseBody.copyWith(
          fontSize: 13.5,
          height: 1.35,
          color: hintInk,
        ),
        filled: true,
        fillColor: fieldFill,
        isDense: true,
        contentPadding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 10 : 12,
          vertical: 11,
        ),
        prefixIcon: prefixIcon != null
            ? Icon(prefixIcon, size: 19, color: labelInk)
            : null,
        suffixIcon: suffixIcon,
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: fieldBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: fieldBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: focusBorder, width: 1.5),
        ),
      );
    }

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

    final uploadBtn = FilledButton.icon(
      onPressed: _submit,
      style: FilledButton.styleFrom(
        backgroundColor: uploadBg,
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
      icon: const Icon(Icons.upload_rounded, size: 18),
      label: const Text(
        'Загрузить',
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
          maxWidth: 540,
          maxHeight: media.size.height * 0.90,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                hPad,
                isNarrow ? 12 : 16,
                isNarrow ? 10 : 14,
                10,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IosSquircleIcon(
                    icon: Icons.upload_file_rounded,
                    color: headerIconBg,
                    size: 36,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Параметры документа',
                          softWrap: true,
                          style: (theme.textTheme.titleMedium ?? baseBody)
                              .copyWith(
                                fontSize: isNarrow ? 16 : 17.5,
                                fontWeight: FontWeight.w700,
                                height: 1.25,
                                color: titleInk,
                              ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Укажите тип, название и описание файла',
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 12.5,
                            height: 1.35,
                            color: labelInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Закрыть',
                    style: IconButton.styleFrom(
                      backgroundColor: closeBg,
                      foregroundColor: closeInk,
                      minimumSize: const Size(36, 36),
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.close_rounded, size: 19),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Divider(height: 1, thickness: 1, color: dividerColor),
            Flexible(
              child: Scrollbar(
                controller: _scrollCtrl,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  padding: EdgeInsets.fromLTRB(hPad, 12, hPad + 4, 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
                        child: Text(
                          'ТИП ДОКУМЕНТА',
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: labelInk,
                          ),
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.all(isNarrow ? 10 : 12),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: cardBorder),
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: widget.types.map((t) {
                            final code = t['code'] ?? 'other';
                            final label = t['label'] ?? code;
                            final isSelected = _selectedType == code;
                            final fg = isSelected ? selInk : titleInk;
                            return Semantics(
                              button: true,
                              selected: isSelected,
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () =>
                                      setState(() => _selectedType = code),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    curve: Curves.easeOutCubic,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isSelected ? selBg : idleBg,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isSelected
                                            ? selBorder
                                            : idleBorder,
                                        width: isSelected ? 1.4 : 1.0,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 1,
                                          ),
                                          child: Icon(
                                            isSelected
                                                ? Icons.check_circle_rounded
                                                : _iconForDocumentType(code),
                                            size: 16,
                                            color: isSelected
                                                ? selInk
                                                : labelInk,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            label,
                                            softWrap: true,
                                            style: baseBody.copyWith(
                                              fontSize: 13,
                                              height: 1.3,
                                              fontWeight: isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: fg,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
                        child: Text(
                          'СВЕДЕНИЯ О ФАЙЛЕ',
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: labelInk,
                          ),
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.all(isNarrow ? 12 : 14),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Название документа',
                              softWrap: true,
                              style: baseBody.copyWith(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                                color: labelInk,
                              ),
                            ),
                            const SizedBox(height: 5),
                            TextField(
                              controller: _titleCtrl,
                              textInputAction: TextInputAction.next,
                              onChanged: (_) => setState(() {}),
                              style: baseBody.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                                color: titleInk,
                              ),
                              decoration: fieldDecoration(
                                hint: widget.initialTitle,
                                prefixIcon: Icons.description_rounded,
                                suffixIcon: _titleCtrl.text.isNotEmpty
                                    ? IconButton(
                                        tooltip: 'Очистить',
                                        icon: Icon(
                                          Icons.cancel_rounded,
                                          size: 18,
                                          color: labelInk,
                                        ),
                                        onPressed: () {
                                          _titleCtrl.clear();
                                          setState(() {});
                                        },
                                      )
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Описание (необязательно)',
                              softWrap: true,
                              style: baseBody.copyWith(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                                color: labelInk,
                              ),
                            ),
                            const SizedBox(height: 5),
                            TextField(
                              controller: _descCtrl,
                              minLines: 2,
                              maxLines: 3,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _submit(),
                              style: baseBody.copyWith(
                                fontSize: 14,
                                height: 1.35,
                                color: titleInk,
                              ),
                              decoration: fieldDecoration(
                                hint: 'Краткое примечание к документу...',
                                hintMaxLines: 2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Divider(height: 1, thickness: 1, color: dividerColor),
            Padding(
              padding: EdgeInsets.fromLTRB(
                hPad,
                10,
                hPad,
                isNarrow ? 12 : 14,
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
                        uploadBtn,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: cancelBtn),
                      const SizedBox(width: 10),
                      Expanded(flex: 2, child: uploadBtn),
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
