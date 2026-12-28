/// Шторка выбора конечного узла участка теплотрассы (iOS 27 Liquid Glass).
///
/// Адаптивна для Mobile / Web / macOS / Windows:
/// - собственный `Material` с фоном → видимые hover / нажатие, курсор-«рука» на десктопе;
/// - прокрутка и ограничение высоты → все 7 типов узлов доступны на узких экранах;
/// - явная кнопка «Отмена».
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/heating_network_models.dart';
import '../../utils/app_theme.dart';
import '../../utils/heating_network_styles.dart';

/// Вариант конечного узла участка.
class SegmentEndNodeOption {
  final NetworkNodeType type;
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String subtitle;

  const SegmentEndNodeOption({
    required this.type,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.iconColor,
  });
}

const List<SegmentEndNodeOption> kSegmentEndNodeOptions = [
  SegmentEndNodeOption(
    type: NetworkNodeType.heatChamber,
    icon: Icons.crop_square_rounded,
    title: 'Тепловая камера (ТК)',
    subtitle: 'Подземная ж/б камера с задвижками и ветвлением',
  ),
  SegmentEndNodeOption(
    type: NetworkNodeType.junction,
    icon: Icons.change_history_rounded,
    title: 'Узел перехода / Стык смены трубы',
    subtitle: 'Смена диаметра, материала или ремонтная врезка',
  ),
  SegmentEndNodeOption(
    type: NetworkNodeType.tee,
    icon: Icons.call_split_rounded,
    title: 'Бескамерный тройник (ответвление)',
    subtitle: 'Ответвление в грунте без строительства камеры',
  ),
  SegmentEndNodeOption(
    type: NetworkNodeType.ctp,
    icon: Icons.apartment_rounded,
    iconColor: HeatingNetworkPalette.steelPpm,
    title: 'ЦТП (Центральный тепловой пункт)',
    subtitle: 'Узел преобразования и распределения теплоносителя',
  ),
  SegmentEndNodeOption(
    type: NetworkNodeType.pns,
    icon: Icons.settings_rounded,
    iconColor: HeatingNetworkPalette.stainlessOrPp,
    title: 'ПНС (Повысительная насосная станция)',
    subtitle: 'Станция поддержания напора в магистрали',
  ),
  SegmentEndNodeOption(
    type: NetworkNodeType.fixedSupport,
    icon: Icons.anchor_rounded,
    iconColor: HeatingNetworkPalette.steelBare,
    title: 'Неподвижная опора (НО)',
    subtitle: 'Жёсткая фиксация трубопровода',
  ),
  SegmentEndNodeOption(
    type: NetworkNodeType.compensator,
    icon: Icons.u_turn_right_rounded,
    iconColor: HeatingNetworkPalette.steelPpuOc,
    title: 'Компенсатор',
    subtitle: 'Сальниковый, сильфонный или П-образный',
  ),
];

/// Показывает шторку выбора конечного узла. Возвращает выбранный тип или `null` при отмене.
Future<NetworkNodeType?> showSegmentEndNodePicker(BuildContext context) {
  return showModalBottomSheet<NetworkNodeType>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (ctx) => const SegmentEndNodePickerSheet(),
  );
}

class SegmentEndNodePickerSheet extends StatefulWidget {
  const SegmentEndNodePickerSheet({super.key});

  @override
  State<SegmentEndNodePickerSheet> createState() =>
      _SegmentEndNodePickerSheetState();
}

class _SegmentEndNodePickerSheetState extends State<SegmentEndNodePickerSheet> {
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
    final isNarrow = media.size.width < 380;
    final maxH = media.size.height * 0.86;

    final sheetBg = theme.scaffoldBackgroundColor;
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final subtitleInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final handleInk =
        isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8);
    final dividerColor =
        isDark ? const Color(0xFF28324A) : const Color(0xFFDCE1EA);
    final cancelBg =
        isDark ? const Color(0xFF171E2E) : Colors.white;
    final cancelFg =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final cancelBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Material(
        key: const ValueKey('segment_end_picker_sheet'),
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 8),
              Center(
                child: Container(
                  width: 38,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: handleInk,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  isNarrow ? 14 : 18,
                  12,
                  isNarrow ? 14 : 18,
                  4,
                ),
                child: Text(
                  'Чем заканчивается этот участок?',
                  softWrap: true,
                  style: (theme.textTheme.titleMedium ?? baseBody).copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: titleInk,
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  isNarrow ? 14 : 18,
                  0,
                  isNarrow ? 14 : 18,
                  10,
                ),
                child: Text(
                  'Выберите тип конечного узла — дальше откроется карточка участка',
                  softWrap: true,
                  style: baseBody.copyWith(
                    fontSize: 12.5,
                    height: 1.35,
                    color: subtitleInk,
                  ),
                ),
              ),
              Divider(height: 1, color: dividerColor),
              Flexible(
                child: Scrollbar(
                  controller: _scrollCtrl,
                  child: ListView.separated(
                    controller: _scrollCtrl,
                    shrinkWrap: true,
                    padding: EdgeInsets.fromLTRB(
                      isNarrow ? 6 : 10,
                      4,
                      isNarrow ? 6 : 10,
                      8,
                    ),
                    itemCount: kSegmentEndNodeOptions.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      indent: isNarrow ? 54 : 58,
                      color: dividerColor,
                    ),
                    itemBuilder: (ctx, i) => _OptionRow(
                      option: kSegmentEndNodeOptions[i],
                      isNarrow: isNarrow,
                    ),
                  ),
                ),
              ),
              Divider(height: 1, color: dividerColor),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  isNarrow ? 12 : 14,
                  8,
                  isNarrow ? 12 : 14,
                  12,
                ),
                child: OutlinedButton(
                  key: const ValueKey('segment_end_picker_cancel'),
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: cancelBg,
                    foregroundColor: cancelFg,
                    side: BorderSide(color: cancelBorder),
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: baseLabel.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('Отмена'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  final SegmentEndNodeOption option;
  final bool isNarrow;

  const _OptionRow({
    required this.option,
    required this.isNarrow,
  });

  (Color fg, Color bg) _resolveIconPalette(bool isDark) {
    return switch (option.type) {
      NetworkNodeType.ctp => isDark
          ? (const Color(0xFF5EEAD4), const Color(0xFF133A3B))
          : (const Color(0xFF0F766E), const Color(0xFFCCFBF1)),
      NetworkNodeType.pns => isDark
          ? (const Color(0xFFA5B4FC), const Color(0xFF252452))
          : (const Color(0xFF3730A3), const Color(0xFFE0E7FF)),
      NetworkNodeType.fixedSupport => isDark
          ? (const Color(0xFFCBD5E1), const Color(0xFF273247))
          : (const Color(0xFF334155), const Color(0xFFE2E8F0)),
      NetworkNodeType.compensator => isDark
          ? (const Color(0xFF67E8F9), const Color(0xFF113545))
          : (const Color(0xFF0E7490), const Color(0xFFCFFAFE)),
      _ => isDark
          ? (const Color(0xFFE2E8F0), const Color(0xFF253047))
          : (const Color(0xFF1E293B), const Color(0xFFE2E8F0)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final (iconFg, iconBg) = _resolveIconPalette(isDark);

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final subtitleInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final chevronInk =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();

    return InkWell(
      key: ValueKey('segment_end_option_${option.type.wire}'),
      borderRadius: BorderRadius.circular(14),
      mouseCursor: SystemMouseCursors.click,
      hoverColor: accent.withValues(alpha: 0.08),
      splashColor: accent.withValues(alpha: 0.14),
      onTap: () {
        HapticFeedback.selectionClick();
        Navigator.pop(context, option.type);
      },
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 6 : 8,
          vertical: 10,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: iconFg.withValues(alpha: isDark ? 0.32 : 0.22),
                ),
              ),
              child: Icon(option.icon, size: 20, color: iconFg),
            ),
            SizedBox(width: isNarrow ? 10 : 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.title,
                    softWrap: true,
                    style: baseBody.copyWith(
                      fontSize: 14,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: titleInk,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    option.subtitle,
                    softWrap: true,
                    style: baseBody.copyWith(
                      fontSize: 12.5,
                      height: 1.3,
                      color: subtitleInk,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 20, color: chevronInk),
          ],
        ),
      ),
    );
  }
}
