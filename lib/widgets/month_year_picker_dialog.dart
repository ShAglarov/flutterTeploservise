import 'package:flutter/material.dart';

import '../utils/app_theme.dart';

/// Полные названия месяцев на русском (индекс 0 = Январь .. 11 = Декабрь).
const List<String> kRussianMonthsFull = [
  'Январь',
  'Февраль',
  'Март',
  'Апрель',
  'Май',
  'Июнь',
  'Июль',
  'Август',
  'Сентябрь',
  'Октябрь',
  'Ноябрь',
  'Декабрь',
];

/// Краткие названия месяцев на русском (индекс 0 = Янв .. 11 = Дек).
const List<String> kRussianMonthsShort = [
  'Янв',
  'Фев',
  'Мар',
  'Апр',
  'Май',
  'Июн',
  'Июл',
  'Авг',
  'Сен',
  'Окт',
  'Ноя',
  'Дек',
];

/// Форматирует дату в «Октябрь 2026».
String formatMonthYearRu(DateTime date) =>
    '${kRussianMonthsFull[date.month - 1]} ${date.year}';

/// Диалог выбора расчётного периода (только месяц и год, без дней календаря).
///
/// Возвращает `DateTime(year, month, 1)` при выборе месяца или `null` при отмене.
Future<DateTime?> showMonthYearPickerDialog({
  required BuildContext context,
  required DateTime initialDate,
  DateTime? currentDate,
  int firstYear = 2020,
  int lastYear = 2100,
  String? title,
}) {
  final safeFirst = firstYear <= lastYear ? firstYear : lastYear;
  final safeLast = lastYear >= firstYear ? lastYear : firstYear;
  return showDialog<DateTime>(
    context: context,
    builder: (ctx) => _MonthYearPickerDialog(
      initialDate: initialDate,
      currentDate: currentDate,
      firstYear: safeFirst,
      lastYear: safeLast,
      title: title,
    ),
  );
}

class _MonthYearPickerDialog extends StatefulWidget {
  final DateTime initialDate;
  final DateTime? currentDate;
  final int firstYear;
  final int lastYear;
  final String? title;

  const _MonthYearPickerDialog({
    required this.initialDate,
    required this.currentDate,
    required this.firstYear,
    required this.lastYear,
    this.title,
  });

  @override
  State<_MonthYearPickerDialog> createState() => _MonthYearPickerDialogState();
}

class _MonthYearPickerDialogState extends State<_MonthYearPickerDialog> {
  late int _pickerYear;
  bool _pickingYear = false;
  ScrollController? _yearScrollCtrl;

  @override
  void initState() {
    super.initState();
    _pickerYear = widget.initialDate.year.clamp(
      widget.firstYear,
      widget.lastYear,
    );
  }

  @override
  void dispose() {
    _yearScrollCtrl?.dispose();
    super.dispose();
  }

  static const double _yearGridSpacing = 8.0;
  static const int _maxVisibleYearRows = 4;

  double _yearRowHeight(double textScale) =>
      (44.0 + (textScale - 1.0) * 10.0).clamp(44.0, 52.0);

  void _toggleYearGrid() {
    setState(() {
      _pickingYear = !_pickingYear;
      if (_pickingYear) {
        _yearScrollCtrl?.dispose();
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final rowHeight = _yearRowHeight(textScale);
        final yearCount = widget.lastYear - widget.firstYear + 1;
        final totalRows = (yearCount + 2) ~/ 3;
        final visibleRows = totalRows.clamp(1, _maxVisibleYearRows);
        final selectedRow = (_pickerYear - widget.firstYear) ~/ 3;
        final maxStartRow = (totalRows - visibleRows).clamp(0, totalRows);
        final startRow = (selectedRow - 1).clamp(0, maxStartRow);
        final offset = startRow * (rowHeight + _yearGridSpacing);
        _yearScrollCtrl = ScrollController(initialScrollOffset: offset);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final media = MediaQuery.of(context);
    final screenWidth = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = screenWidth < 380;
    final stackActions = isNarrow && textScale > 1.15;

    final titleInk = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final cellBg = isDark ? const Color(0xFF212736) : const Color(0xFFF4F6FA);
    final cellBorder =
        isDark ? const Color(0xFF364159) : const Color(0xFFCBD5E1);
    final selectedBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF005FCC);
    final selectedBorder =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF004799);
    final todayBg = isDark ? const Color(0xFF1A2942) : const Color(0xFFEAF3FF);
    final todayBorder =
        isDark ? const Color(0xFF60A5FA) : const Color(0xFF005FCC);
    final todayInk = isDark ? const Color(0xFFBAE6FD) : const Color(0xFF004799);
    final actionInk =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF005FCC);
    final baseLabel = theme.textTheme.labelLarge ?? const TextStyle();

    final now = widget.currentDate ?? DateTime.now();
    final todayInRange =
        now.year >= widget.firstYear && now.year <= widget.lastYear;
    final yearCount = widget.lastYear - widget.firstYear + 1;

    final todayButton = TextButton(
      onPressed: () =>
          Navigator.pop(context, DateTime(now.year, now.month, 1)),
      style: TextButton.styleFrom(
        foregroundColor: actionInk,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: isNarrow ? BorderSide(color: cellBorder) : BorderSide.none,
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: const Text('Текущий месяц'),
    );

    final cancelButton = TextButton(
      onPressed: () => Navigator.pop(context),
      style: TextButton.styleFrom(
        foregroundColor: actionInk,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: isNarrow ? BorderSide(color: cellBorder) : BorderSide.none,
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: const Text('Отмена'),
    );

    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 24,
        vertical: isNarrow ? 14 : 24,
      ),
      titlePadding: EdgeInsets.fromLTRB(
        isNarrow ? 14 : 20,
        isNarrow ? 14 : 18,
        isNarrow ? 14 : 20,
        4,
      ),
      contentPadding: EdgeInsets.fromLTRB(
        isNarrow ? 14 : 20,
        8,
        isNarrow ? 14 : 20,
        10,
      ),
      actionsPadding: EdgeInsets.fromLTRB(
        isNarrow ? 14 : 20,
        0,
        isNarrow ? 14 : 20,
        12,
      ),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.title != null && widget.title!.trim().isNotEmpty) ...[
            Text(
              widget.title!,
              textAlign: TextAlign.center,
              softWrap: true,
              style: (theme.textTheme.titleMedium ?? baseLabel).copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                height: 1.25,
                color: titleInk,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                key: const ValueKey('month_picker_prev_year'),
                tooltip: 'Предыдущий год',
                onPressed: !_pickingYear && _pickerYear > widget.firstYear
                    ? () => setState(() => _pickerYear--)
                    : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: InkWell(
                    key: const ValueKey('month_picker_year_toggle'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: _toggleYearGrid,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$_pickerYear',
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            _pickingYear
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 20,
                            color: accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('month_picker_next_year'),
                tooltip: 'Следующий год',
                onPressed: !_pickingYear && _pickerYear < widget.lastYear
                    ? () => setState(() => _pickerYear++)
                    : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ],
      ),
      content: SizedBox(
        width: 340,
        child: _pickingYear
            ? Builder(
                builder: (context) {
                  final rowHeight = _yearRowHeight(textScale);
                  final totalRows = (yearCount + 2) ~/ 3;
                  final visibleRows = totalRows.clamp(1, _maxVisibleYearRows);
                  final gridHeight = visibleRows * rowHeight +
                      (visibleRows - 1) * _yearGridSpacing;
                  final scrollable = totalRows > visibleRows;
                  return SizedBox(
                    height: gridHeight,
                    child: Scrollbar(
                      controller: _yearScrollCtrl,
                      thumbVisibility: scrollable,
                      child: GridView.builder(
                        controller: _yearScrollCtrl,
                        padding: EdgeInsets.only(right: scrollable ? 10 : 0),
                        itemCount: yearCount,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: _yearGridSpacing,
                          crossAxisSpacing: _yearGridSpacing,
                          mainAxisExtent: rowHeight,
                        ),
                        itemBuilder: (ctx, index) {
                          final year = widget.firstYear + index;
                          final isSelected = year == _pickerYear;
                          final isThisYear = year == now.year;
                          final bg = isSelected
                              ? selectedBg
                              : isThisYear
                                  ? todayBg
                                  : cellBg;
                          final border = isSelected
                              ? BorderSide(color: selectedBorder, width: 1.5)
                              : isThisYear
                                  ? BorderSide(color: todayBorder, width: 1.6)
                                  : BorderSide(color: cellBorder, width: 1.0);
                          final fg = isSelected
                              ? Colors.white
                              : isThisYear
                                  ? todayInk
                                  : titleInk;
                          return Semantics(
                            button: true,
                            selected: isSelected,
                            child: Material(
                              color: bg,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: border,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                key: ValueKey('month_picker_y_$year'),
                                onTap: () => setState(() {
                                  _pickerYear = year;
                                  _pickingYear = false;
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  child: Center(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (isSelected) ...[
                                            const ExcludeSemantics(
                                              child: Icon(
                                                Icons.check_rounded,
                                                size: 14,
                                                color: Colors.white,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                          ] else if (isThisYear) ...[
                                            ExcludeSemantics(
                                              child: Container(
                                                width: 6,
                                                height: 6,
                                                decoration: BoxDecoration(
                                                  color: todayBorder,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                          ],
                                          Text(
                                            '$year',
                                            maxLines: 1,
                                            style: baseLabel.copyWith(
                                              fontSize: 14,
                                              fontWeight:
                                                  isSelected || isThisYear
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                              color: fg,
                                              height: 1.2,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final useTwoCols = constraints.maxWidth < 290 * textScale;
                  final monthRowHeight =
                      (42.0 + (textScale - 1.0) * 10.0).clamp(44.0, 50.0);
                  return SingleChildScrollView(
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: 12,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: useTwoCols ? 2 : 3,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        mainAxisExtent: monthRowHeight,
                      ),
                      itemBuilder: (ctx, index) {
                        final month = index + 1;
                        final isSelected =
                            _pickerYear == widget.initialDate.year &&
                                month == widget.initialDate.month;
                        final isTodayMonth =
                            _pickerYear == now.year && month == now.month;
                        final bg = isSelected
                            ? selectedBg
                            : isTodayMonth
                                ? todayBg
                                : cellBg;
                        final border = isSelected
                            ? BorderSide(color: selectedBorder, width: 1.5)
                            : isTodayMonth
                                ? BorderSide(color: todayBorder, width: 1.6)
                                : BorderSide(color: cellBorder, width: 1.0);
                        final fg = isSelected
                            ? Colors.white
                            : isTodayMonth
                                ? todayInk
                                : titleInk;

                        return Semantics(
                          button: true,
                          selected: isSelected,
                          child: Material(
                            color: bg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: border,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: ValueKey('month_picker_m_$month'),
                              onTap: () => Navigator.pop(
                                ctx,
                                DateTime(_pickerYear, month, 1),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (isSelected) ...[
                                          const ExcludeSemantics(
                                            child: Icon(
                                              Icons.check_rounded,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                        ] else if (isTodayMonth) ...[
                                          ExcludeSemantics(
                                            child: Container(
                                              width: 6,
                                              height: 6,
                                              decoration: BoxDecoration(
                                                color: todayBorder,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                        ],
                                        Text(
                                          kRussianMonthsFull[index],
                                          maxLines: 1,
                                          style: baseLabel.copyWith(
                                            fontSize: 13.5,
                                            fontWeight:
                                                isSelected || isTodayMonth
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                            color: fg,
                                            height: 1.2,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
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
              Divider(height: 1, color: cellBorder),
              const SizedBox(height: 10),
              if (stackActions) ...[
                if (todayInRange) ...[
                  todayButton,
                  const SizedBox(height: 8),
                ],
                cancelButton,
              ] else if (isNarrow)
                Row(
                  children: [
                    if (todayInRange) ...[
                      Expanded(flex: 3, child: todayButton),
                      const SizedBox(width: 8),
                      Expanded(flex: 2, child: cancelButton),
                    ] else
                      Expanded(child: cancelButton),
                  ],
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (todayInRange) ...[
                      todayButton,
                      const SizedBox(width: 8),
                    ],
                    cancelButton,
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
