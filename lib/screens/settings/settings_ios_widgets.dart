import 'package:flutter/material.dart';
import '../../utils/app_theme.dart';
import 'settings_catalog.dart';

/// Фирменная iOS-иконка в скруглённом квадрате (squircle) с мягким градиентом
/// и тонким световым бликом сверху.
class SettingsSquircleIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color? secondaryColor;
  final double size;
  final double? iconSize;

  const SettingsSquircleIcon({
    super.key,
    required this.icon,
    required this.color,
    this.secondaryColor,
    this.size = 32,
    this.iconSize,
  });

  @override
  Widget build(BuildContext context) {
    final topColor = Color.lerp(color, Colors.white, 0.18) ?? color;
    final bottomColor =
        secondaryColor ?? (Color.lerp(color, Colors.black, 0.14) ?? color);
    final radius = size * 0.27;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [topColor, bottomColor],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: Colors.white.withAlpha(42),
          width: 0.6,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withAlpha(55),
            blurRadius: size * 0.25,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        color: Colors.white,
        size: iconSize ?? size * 0.56,
      ),
    );
  }
}

/// iOS 26/27 Inset Grouped стеклянная карточка с автоматическими разделителями.
class SettingsGlassGroup extends StatelessWidget {
  final List<Widget> children;
  final double dividerIndent;
  final EdgeInsetsGeometry? margin;
  final String? footer;

  const SettingsGlassGroup({
    super.key,
    required this.children,
    this.dividerIndent = 60,
    this.margin,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = Theme.of(context).colorScheme.surface;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final secondaryColor = settingsSecondaryTextColor(context);
    final hasFooter = footer != null && footer!.isNotEmpty;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.glassBorder(context),
          width: 0.75,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withAlpha(10),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 0.75,
                thickness: 0.75,
                color: onSurface.withAlpha(isDark ? 18 : 14),
                indent: dividerIndent,
                endIndent: 16,
              ),
          ],
          if (hasFooter) ...[
            Divider(
              height: 0.75,
              thickness: 0.75,
              color: onSurface.withAlpha(isDark ? 22 : 16),
            ),
            Container(
              width: double.infinity,
              color: onSurface.withAlpha(isDark ? 12 : 7),
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1.5),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 14.5,
                      color: secondaryColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _settingsReadableText(
                      context,
                      footer!,
                      style: TextStyle(
                        color: secondaryColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Контрастный вторичный цвет текста настроек для светлой и тёмной тем.
Color settingsSecondaryTextColor(BuildContext context) {
  return Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFC7C7CC)
      : const Color(0xFF484850);
}

final _settingsCodeHyphenRe = RegExp(
  r'(\d)-([А-ЯЁа-яёA-Za-z0-9])|([А-ЯЁA-Z]{2,})-(\d)',
);
final _settingsPrepWordRe = RegExp(
  r'(?<=^|[\s(«])(и|в|с|к|о|у|из|по|на|от|до|за|для|при|без) ([А-ЯЁа-яёA-Za-z0-9«».\-]{2,})(\u00A0)?',
  caseSensitive: false,
);
final _settingsShortTailRe = RegExp(
  r'([А-ЯЁа-яёA-Za-z0-9«».\-]+) ([A-Za-zА-ЯЁа-яё0-9«».\-]{1,8}[.!?]?)$',
);

/// Неразрывные связки для аккуратных переносов без изменения исходного текста.
String _formatSettingsTypography(
  String text, {
  bool largeScale = false,
  bool bindShortTail = true,
}) {
  var out = text
      .replaceAll(' → ', '\u00A0→ ')
      .replaceAll(' / ', '\u00A0/\u00A0')
      .replaceAllMapped(
        _settingsCodeHyphenRe,
        (m) => m.group(1) != null
            ? '${m.group(1)}\u2060-\u2060${m.group(2)}'
            : '${m.group(3)}\u2060-\u2060${m.group(4)}',
      );
  if (bindShortTail) {
    out = out.replaceAllMapped(_settingsShortTailRe, (m) {
      final prev = m.group(1)!;
      final tail = m.group(2)!;
      if (largeScale && prev.length + 1 + tail.length > 17) {
        return m.group(0)!;
      }
      return '$prev\u00A0$tail';
    });
  }
  out = out.replaceAllMapped(_settingsPrepWordRe, (m) {
    final prep = m.group(1)!;
    final word = m.group(2)!;
    final trailingNbsp = m.group(3) ?? '';
    if (largeScale &&
        (trailingNbsp.isNotEmpty || prep.length + 1 + word.length > 13)) {
      return m.group(0)!;
    }
    return '$prep\u00A0$word$trailingNbsp';
  });
  return out;
}

/// Текст с неразрывными переносами и исходным `semanticsLabel` для поиска и тестов.
Widget _settingsReadableText(
  BuildContext context,
  String text, {
  required TextStyle style,
  TextAlign? textAlign,
  int? maxLines,
  TextOverflow? overflow,
  bool bindShortTail = true,
}) {
  final largeScale = MediaQuery.textScalerOf(context).scale(12.5) > 15.5;
  final formatted = _formatSettingsTypography(
    text,
    largeScale: largeScale,
    bindShortTail: bindShortTail,
  );
  if (formatted == text) {
    return Text(
      text,
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
  return Text.rich(
    TextSpan(text: formatted, semanticsLabel: text),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
  );
}

/// Заголовок подсекции в стиле iOS Settings.
class SettingsSectionLabel extends StatelessWidget {
  final String text;

  const SettingsSectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: settingsSecondaryTextColor(context),
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// Подпись-подсказка под группой настроек.
class SettingsSectionFooter extends StatelessWidget {
  final String text;

  const SettingsSectionFooter(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: _settingsReadableText(
        context,
        text,
        style: TextStyle(
          color: settingsSecondaryTextColor(context),
          fontSize: 12,
          fontWeight: FontWeight.w400,
          height: 1.35,
        ),
      ),
    );
  }
}

/// Вводная карточка раздела вверху экрана категории (фишка iOS 18/26/27 Settings):
/// новичок сразу понимает, для чего этот раздел и что в нём можно сделать.
class SettingsCategoryIntroCard extends StatelessWidget {
  final SettingsCategory category;
  final bool showTitle;

  const SettingsCategoryIntroCard({
    super.key,
    required this.category,
    this.showTitle = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final surface = Theme.of(context).colorScheme.surface;
    final descriptionColor =
        isDark ? const Color(0xFFD8D8DE) : const Color(0xFF3A3A42);

    if (!showTitle) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 330;
          return Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(
              horizontal: narrow ? 12 : 14,
              vertical: narrow ? 10 : 12,
            ),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppTheme.glassBorder(context),
                width: 0.75,
              ),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  category.color.withAlpha(isDark ? 30 : 18),
                  surface,
                ],
                stops: const [0.0, 0.72],
              ),
            ),
            child: narrow
                ? IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: 3.5,
                          decoration: BoxDecoration(
                            color: category.color,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _settingsReadableText(
                            context,
                            category.introDescription,
                            style: TextStyle(
                              color: descriptionColor,
                              fontSize: 12.5,
                              height: 1.32,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SettingsSquircleIcon(
                        icon: category.icon,
                        color: category.color,
                        secondaryColor: category.secondaryColor,
                        size: 36,
                        iconSize: 20,
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: _settingsReadableText(
                          context,
                          category.introDescription,
                          style: TextStyle(
                            color: descriptionColor,
                            fontSize: 13.5,
                            height: 1.38,
                          ),
                        ),
                      ),
                    ],
                  ),
          );
        },
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppTheme.glassBorder(context),
          width: 0.75,
        ),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            category.color.withAlpha(isDark ? 34 : 20),
            surface,
          ],
          stops: const [0.0, 0.58],
        ),
      ),
      child: Column(
        children: [
          SettingsSquircleIcon(
            icon: category.icon,
            color: category.color,
            secondaryColor: category.secondaryColor,
            size: 52,
            iconSize: 28,
          ),
          const SizedBox(height: 12),
          Text(
            category.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: onSurface,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 6),
          _settingsReadableText(
            context,
            category.introDescription,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: descriptionColor,
              fontSize: 13.5,
              height: 1.38,
            ),
          ),
        ],
      ),
    );
  }
}

/// Навигационная строка настроек в стиле iOS 26/27.
class SettingsNavTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color? secondaryIconColor;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final int badgeCount;
  final bool badgeIsError;
  final bool showChevron;
  final bool isDestructive;
  final bool isSelected;
  final bool relaxed;
  final Color? subtitleStatusColor;
  final bool splitStatusDescription;
  final VoidCallback? onTap;

  const SettingsNavTile({
    super.key,
    required this.icon,
    required this.iconColor,
    this.secondaryIconColor,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.badgeCount = 0,
    this.badgeIsError = false,
    this.showChevron = true,
    this.isDestructive = false,
    this.isSelected = false,
    this.relaxed = false,
    this.subtitleStatusColor,
    this.splitStatusDescription = false,
    this.onTap,
  });

  Widget _buildSubtitle(
    BuildContext context, {
    required String text,
    required Color subtitleColor,
    required bool narrowTile,
  }) {
    final baseStyle = TextStyle(
      color: subtitleColor,
      fontSize: 12.5,
      height: relaxed ? 1.34 : 1.25,
    );
    if (subtitleStatusColor != null) {
      final largeScale = MediaQuery.textScalerOf(context).scale(12.5) > 15.5;
      final sepIdx = splitStatusDescription ? text.indexOf(' · ') : -1;
      if (sepIdx > 0) {
        final statusPart = text.substring(0, sepIdx);
        final descPart = text.substring(sepIdx + 3);
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: _formatSettingsTypography(
                  statusPart,
                  largeScale: largeScale,
                  bindShortTail: false,
                ),
                semanticsLabel: '$statusPart · ',
                style: baseStyle.copyWith(
                  color: subtitleStatusColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              TextSpan(
                text: '\n${_formatSettingsTypography(descPart, largeScale: largeScale)}',
                semanticsLabel: descPart,
                style: baseStyle,
              ),
            ],
          ),
          style: baseStyle,
          maxLines: narrowTile ? null : 2,
          overflow: narrowTile ? null : TextOverflow.ellipsis,
        );
      }
      return _settingsReadableText(
        context,
        text,
        maxLines: narrowTile ? null : 2,
        overflow: narrowTile ? null : TextOverflow.ellipsis,
        style: baseStyle.copyWith(
          color: subtitleStatusColor,
          fontWeight: FontWeight.w700,
        ),
      );
    }
    return _settingsReadableText(
      context,
      text,
      maxLines: narrowTile ? null : 2,
      overflow: narrowTile ? null : TextOverflow.ellipsis,
      style: baseStyle,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final secondaryColor = settingsSecondaryTextColor(context);
    final accent = isDark ? AppTheme.primaryBlue : AppTheme.primaryBlueLight;
    final hasTrailingText =
        badgeCount <= 0 && trailingText != null && trailingText!.isNotEmpty;
    final largeText = MediaQuery.textScalerOf(context).scale(14) > 16.5;

    return Material(
      color: isSelected ? accent.withAlpha(isDark ? 36 : 22) : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrowTile = constraints.maxWidth < 310 || largeText;
            final compactHorizontal = constraints.maxWidth < 310;
            final stackTrailing = hasTrailingText && narrowTile;
            final subtitleColor = relaxed
                ? (isDark ? const Color(0xFFB8B8C2) : const Color(0xFF55555F))
                : secondaryColor;
            return Padding(
              padding: EdgeInsets.symmetric(
                horizontal: compactHorizontal ? 12 : 14,
                vertical: relaxed ? 13 : 11,
              ),
              child: Row(
                children: [
                  SettingsSquircleIcon(
                    icon: icon,
                    color: iconColor,
                    secondaryColor: secondaryIconColor,
                    size: 32,
                  ),
                  SizedBox(width: compactHorizontal ? 11 : 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (relaxed)
                          _settingsReadableText(
                            context,
                            title,
                            bindShortTail: false,
                            style: TextStyle(
                              color: isDestructive
                                  ? (isDark ? AppTheme.errorRed : AppTheme.errorRedLight)
                                  : onSurface,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.15,
                              height: 1.28,
                            ),
                          )
                        else
                          Text(
                            title,
                            style: TextStyle(
                              color: isDestructive
                                  ? (isDark ? AppTheme.errorRed : AppTheme.errorRedLight)
                                  : onSurface,
                              fontSize: 15.5,
                              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                              letterSpacing: -0.15,
                            ),
                          ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          SizedBox(height: relaxed ? 6 : 2),
                          _buildSubtitle(
                            context,
                            text: subtitle!,
                            subtitleColor: subtitleColor,
                            narrowTile: narrowTile,
                          ),
                        ],
                        if (stackTrailing) ...[
                          const SizedBox(height: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: onSurface.withAlpha(isDark ? 24 : 12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: onSurface.withAlpha(isDark ? 34 : 22),
                                width: 0.7,
                              ),
                            ),
                            child: Text(
                              trailingText!,
                              style: TextStyle(
                                color: secondaryColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (badgeCount > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeIsError
                            ? (isDark ? AppTheme.errorRed : AppTheme.errorRedLight)
                            : accent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        badgeCount > 99 ? '99+' : '$badgeCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ] else if (hasTrailingText && !stackTrailing) ...[
                    const SizedBox(width: 10),
                    Text(
                      trailingText!,
                      style: TextStyle(
                        color: secondaryColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (showChevron) ...[
                    SizedBox(width: compactHorizontal ? 2 : 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: onSurface.withAlpha(isDark ? 150 : 135),
                      size: compactHorizontal ? 18 : 20,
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

/// Капсульная стеклянная строка поиска в стиле iOS 26/27.
class SettingsSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isSearching;
  final ValueChanged<String> onChanged;
  final VoidCallback onCancel;

  const SettingsSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isSearching,
    required this.onChanged,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final secondaryColor = settingsSecondaryTextColor(context);
    final accent = isDark ? AppTheme.primaryBlue : AppTheme.primaryBlueLight;
    final hasText = controller.text.isNotEmpty;

    return Row(
      children: [
        Expanded(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            constraints: const BoxConstraints(minHeight: 44),
            decoration: BoxDecoration(
              color: isDark
                  ? Theme.of(context).colorScheme.surface
                  : Colors.white,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isSearching
                    ? accent.withAlpha(180)
                    : AppTheme.glassBorder(context),
                width: isSearching ? 1.3 : 0.8,
              ),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withAlpha(10),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(color: onSurface, fontSize: 15.5),
              decoration: InputDecoration(
                filled: false,
                hintText: 'Поиск по настройкам...',
                hintStyle: TextStyle(
                  color: secondaryColor,
                  fontSize: 15,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: isSearching ? accent : secondaryColor,
                  size: 21,
                ),
                suffixIcon: hasText
                    ? IconButton(
                        tooltip: 'Очистить',
                        icon: Icon(
                          Icons.cancel_rounded,
                          color: secondaryColor,
                          size: 19,
                        ),
                        onPressed: () {
                          controller.clear();
                          onChanged('');
                        },
                      )
                    : null,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                isDense: true,
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: isSearching
              ? Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: TextButton(
                    onPressed: onCancel,
                    style: TextButton.styleFrom(
                      foregroundColor: accent,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 40),
                    ),
                    child: const Text(
                      'Отмена',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

/// Текст с мягкой подсветкой совпавших токенов поиска (учитывает `ё` ↔ `е`).
class HighlightedText extends StatelessWidget {
  final String text;
  final String query;
  final TextStyle style;
  final int maxLines;

  const HighlightedText({
    super.key,
    required this.text,
    required this.query,
    required this.style,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final normalizedQuery = normalizeSettingsQuery(query);
    if (normalizedQuery.isEmpty) {
      return Text(
        text,
        style: style,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
      );
    }

    final tokens = normalizedQuery
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) {
      return Text(
        text,
        style: style,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
      );
    }

    // Посимвольная нормализация гарантирует совпадение индексов с исходным text.
    final normalizedChars = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      final ch = text[i].toLowerCase();
      normalizedChars.write(ch == 'ё' ? 'е' : ch);
    }
    final normalizedText = normalizedChars.toString();

    final highlighted = List<bool>.filled(text.length, false);
    for (final token in tokens) {
      int start = 0;
      while (true) {
        final idx = normalizedText.indexOf(token, start);
        if (idx == -1) break;
        for (int i = idx; i < idx + token.length && i < text.length; i++) {
          highlighted[i] = true;
        }
        start = idx + token.length;
      }
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF90D0FF) : const Color(0xFF004D93);
    final spans = <TextSpan>[];

    int i = 0;
    while (i < text.length) {
      final isHit = highlighted[i];
      int j = i + 1;
      while (j < text.length && highlighted[j] == isHit) {
        j++;
      }
      final chunk = text.substring(i, j);
      spans.add(
        TextSpan(
          text: chunk,
          style: isHit
              ? style.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w700,
                  backgroundColor: accent.withAlpha(isDark ? 42 : 28),
                )
              : style,
        ),
      );
      i = j;
    }

    // Сохраняем шрифт приложения и системный масштаб при подсветке совпадений.
    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
    );
  }
}
