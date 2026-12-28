import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kReleaseMode;
import 'package:flutter/material.dart';

import '../models/address_matcher_models.dart';
import '../utils/app_theme.dart';
import '../utils/constants.dart';
import '../widgets/ios_ui.dart';

/// Карточка выбора одного из двух списков на Шаге 1
/// («Что проверяем» или «С чем сравниваем (Эталон)»).
class SourceSelectorCard extends StatefulWidget {
  final bool isSource;
  final bool isApartmentsMode;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final MatcherSideState side;
  final ServerDbSummary? serverDb;
  final bool templatesAvailable;
  final bool uploading;
  final double? uploadProgress;
  final VoidCallback onPickFile;
  final ValueChanged<String> onSelectKind;
  final ValueChanged<String> onSelectTemplateKey;
  final ValueChanged<String> onSelectServerScope;
  final ValueChanged<int?> onSelectBoilerHouse;
  final ValueChanged<MatcherSideState> onSideChanged;

  const SourceSelectorCard({
    super.key,
    required this.isSource,
    this.isApartmentsMode = false,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.side,
    required this.serverDb,
    required this.templatesAvailable,
    required this.uploading,
    this.uploadProgress,
    required this.onPickFile,
    required this.onSelectKind,
    required this.onSelectTemplateKey,
    required this.onSelectServerScope,
    required this.onSelectBoilerHouse,
    required this.onSideChanged,
  });

  @override
  State<SourceSelectorCard> createState() => _SourceSelectorCardState();
}

class _SourceSelectorCardState extends State<SourceSelectorCard> {
  late bool _showMultiCols = widget.side.columnMode == 'multi';
  bool _showPreview = false;

  @override
  void didUpdateWidget(covariant SourceSelectorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.side.columnMode == 'multi' && oldWidget.side.columnMode != 'multi') {
      _showMultiCols = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.side;
    final sdb = widget.serverDb;
    final sheet = side.currentSheet;
    final cols = sheet?.columns ?? const <String>[];
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = media.size.width < 380;
    final onSurface = theme.colorScheme.onSurface;
    final accent = AppTheme.accent(context);

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final subtitleInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final readyInk =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF146C2E);
    final segSelectedBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final segIdleBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final segIdleFg =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
    final segBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final trayBg =
        isDark ? const Color(0xFF121826) : const Color(0xFFF1F5F9);
    final trayBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final focusBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final segButtonStyle = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return segSelectedBg;
        return segIdleBg;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return segIdleFg;
      }),
      iconColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return segIdleFg;
      }),
      side: WidgetStatePropertyAll(BorderSide(color: segBorder)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      textStyle: WidgetStatePropertyAll(
        baseLabel.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          height: 1.25,
        ),
      ),
    );

    Widget buildAdaptiveSegments({
      required double wideThreshold,
      required String selectedValue,
      required List<({String value, String label, IconData icon})> options,
      required double iconSize,
      required ValueChanged<String> onChanged,
    }) {
      return LayoutBuilder(
        builder: (segCtx, constraints) {
          if (constraints.maxWidth >= wideThreshold * textScale) {
            return SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                style: segButtonStyle,
                segments: [
                  for (final opt in options)
                    ButtonSegment(
                      value: opt.value,
                      label: Text(
                        opt.label,
                        softWrap: true,
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      icon: Icon(opt.icon, size: iconSize),
                    ),
                ],
                selected: {selectedValue},
                onSelectionChanged: (sel) => onChanged(sel.first),
              ),
            );
          }

          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: trayBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: trayBorder),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final opt in options)
                  Builder(
                    builder: (_) {
                      final isSelected = opt.value == selectedValue;
                      final fg = isSelected ? Colors.white : segIdleFg;
                      return Semantics(
                        button: true,
                        selected: isSelected,
                        child: Material(
                          color: isSelected ? segSelectedBg : segIdleBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: isSelected ? segSelectedBg : segBorder,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () {
                              if (!isSelected) onChanged(opt.value);
                            },
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 42),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isSelected
                                          ? Icons.check_rounded
                                          : opt.icon,
                                      size: iconSize,
                                      color: fg,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        opt.label,
                                        softWrap: true,
                                        style: baseLabel.copyWith(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          height: 1.25,
                                          color: fg,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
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
                    },
                  ),
              ],
            ),
          );
        },
      );
    }

    final scopeValues = const <String>['all', 'unlinked', 'linked'];
    final scopeLabels = <String, String>{
      'all': side.kind == 'server_accounts'
          ? 'Все лицевые счета (${sdb?.totalAccounts ?? 0})'
          : 'Все дома организации (${sdb?.totalLocations ?? 0})',
      'unlinked': side.kind == 'server_accounts'
          ? 'По домам без котельной'
          : 'Только без котельной (${sdb?.unlinkedLocations ?? 0})',
      'linked': side.kind == 'server_accounts'
          ? 'По домам с котельной'
          : 'Только с котельной (${sdb?.linkedLocations ?? 0})',
    };
    final scopeFieldStyle = baseBody.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: titleInk,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return IosGlassCard(
      padding: EdgeInsets.all(isNarrow ? 12 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  IosSquircleIcon(
                    icon: widget.icon,
                    color: widget.iconColor,
                    size: 36,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 15.5,
                            height: 1.28,
                            color: titleInk,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.subtitle,
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 12.5,
                            height: 1.38,
                            color: subtitleInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (side.isReady) ...[
                    const SizedBox(width: 6),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: readyInk,
                        size: 20,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),

              // Выбор источника: Файл / База сервера (/ Шаблон)
              buildAdaptiveSegments(
                wideThreshold: widget.templatesAvailable ? 460 : 320,
                selectedValue: side.isServerKind ? 'server_db' : side.kind,
                options: [
                  (
                    value: 'upload',
                    label: 'Файл',
                    icon: Icons.upload_file_rounded,
                  ),
                  (
                    value: 'server_db',
                    label: 'База (${sdb?.totalLocations ?? 0})',
                    icon: Icons.storage_rounded,
                  ),
                  if (widget.templatesAvailable)
                    (
                      value: 'template',
                      label: 'Шаблон',
                      icon: Icons.description_outlined,
                    ),
                ],
                iconSize: 16,
                onChanged: widget.onSelectKind,
              ),
              const SizedBox(height: 12),

              if (side.isServerKind) ...[
                if ((sdb?.totalAccounts ?? 0) > 0 ||
                    side.kind == 'server_accounts') ...[
                  buildAdaptiveSegments(
                    wideThreshold: 460,
                    selectedValue: side.kind,
                    options: [
                      (
                        value: 'server_db',
                        label: 'Дома (${sdb?.totalLocations ?? 0})',
                        icon: Icons.apartment_rounded,
                      ),
                      (
                        value: 'server_accounts',
                        label: 'Лицевые счета (${sdb?.totalAccounts ?? 0})',
                        icon: Icons.badge_outlined,
                      ),
                    ],
                    iconSize: 15,
                    onChanged: widget.onSelectKind,
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  side.kind == 'server_accounts'
                      ? 'Какие лицевые счета взять с сервера'
                      : 'Какие дома взять с сервера',
                  softWrap: true,
                  style: baseBody.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: subtitleInk,
                  ),
                ),
                const SizedBox(height: 5),
                DropdownButtonFormField<String>(
                  key: ValueKey(
                    'scope_${widget.isSource}_${side.kind}_${side.serverScope}',
                  ),
                  isExpanded: true,
                  isDense: false,
                  itemHeight: null,
                  initialValue: side.serverScope,
                  iconEnabledColor: subtitleInk,
                  style: scopeFieldStyle,
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: fieldFill,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: isNarrow ? 10 : 12,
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
                      borderSide: BorderSide(color: focusBorder, width: 1.5),
                    ),
                  ),
                  selectedItemBuilder: (menuCtx) => [
                    for (final code in scopeValues)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            scopeLabels[code]!,
                            softWrap: true,
                            style: scopeFieldStyle,
                          ),
                        ),
                      ),
                  ],
                  items: [
                    for (final code in scopeValues)
                      DropdownMenuItem(
                        value: code,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            scopeLabels[code]!,
                            softWrap: true,
                            style: scopeFieldStyle,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) widget.onSelectServerScope(v);
                  },
                ),
            if ((sdb?.boilerHouses ?? const []).isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<int?>(
                key: ValueKey('bh_${widget.isSource}_${side.boilerHouseId}'),
                isExpanded: true,
                initialValue: side.boilerHouseId,
                decoration: const InputDecoration(
                  labelText: 'Котельная (необязательно)',
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Все котельные'),
                  ),
                  for (final bh in sdb!.boilerHouses)
                    DropdownMenuItem<int?>(
                      value: bh.id,
                      child: Text(bh.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: widget.onSelectBoilerHouse,
              ),
            ],
            if (side.serverPreview != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      side.kind == 'server_accounts'
                          ? 'Найдено на сервере: ${side.serverPreview!.totalCount} ЛС'
                          : 'Найдено на сервере: ${side.serverPreview!.totalCount} домов',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ),
                  if (side.serverPreview!.previewRows.isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () =>
                          setState(() => _showPreview = !_showPreview),
                      child: Text(
                        _showPreview ? 'Скрыть пример' : 'Пример строк',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
              if (_showPreview && side.serverPreview!.previewRows.isNotEmpty)
                _buildPreviewTable(
                  context,
                  side.serverPreview!.columns.take(3).toList(),
                  side.serverPreview!.previewRows,
                ),
            ],
          ] else ...[
            if (side.kind == 'upload') ...[
              Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: widget.uploading ? null : widget.onPickFile,
                    icon: widget.uploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.folder_open_rounded, size: 18),
                    label: Text(
                      side.fileInfo == null
                          ? 'Выбрать .xlsx / .csv'
                          : 'Заменить файл',
                    ),
                  ),
                  Text(
                    side.fileInfo?.filename ?? 'Файл не выбран',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: side.fileInfo != null
                          ? onSurface
                          : onSurface.withAlpha(130),
                    ),
                  ),
                ],
              ),
              if (widget.uploading && widget.uploadProgress != null) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: widget.uploadProgress!.clamp(0.0, 1.0),
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 4),
                Text(
                  'Загрузка файла: ${(widget.uploadProgress!.clamp(0.0, 1.0) * 100).toStringAsFixed(0)}%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ],
            ] else
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: side.fileInfo?.templateKey ??
                    (widget.isSource ? 'compare' : 'reference'),
                decoration: const InputDecoration(
                  labelText: 'Файл из папки Шаблоны',
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'compare',
                    child: Text('сравнение.xlsx'),
                  ),
                  DropdownMenuItem(
                    value: 'reference',
                    child: Text('адреса для сравнения.xlsx'),
                  ),
                ],
                onChanged: (k) {
                  if (k != null) widget.onSelectTemplateKey(k);
                },
              ),

            if (side.fileInfo != null && sheet != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      sheet.rowCountEstimated
                          ? 'Строк в таблице: ~${sheet.rowCount}'
                          : 'Строк в таблице: ${sheet.rowCount}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (sheet.previewRows.isNotEmpty)
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () =>
                          setState(() => _showPreview = !_showPreview),
                      child: Text(
                        _showPreview ? 'Скрыть пример' : 'Пример строк',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
              if (sheet.largeFileWarning || sheet.rowCount > 50000) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppTheme.orange(context).withAlpha(22),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppTheme.orange(context).withAlpha(90),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 16,
                        color: AppTheme.orange(context),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          sheet.exceedsMaxRows
                              ? 'Большая таблица (${sheet.rowCount} строк) — обработка займёт несколько минут, будут взяты первые ${side.fileInfo!.maxRowsLimit} строк.'
                              : 'Большая таблица (${sheet.rowCount} строк) — обработка может занять несколько минут.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.orange(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 6),

              if (side.fileInfo!.sheets.length > 1) ...[
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: sheet.name,
                  decoration: const InputDecoration(
                    labelText: 'Лист таблицы',
                    isDense: true,
                  ),
                  items: [
                    for (final s in side.fileInfo!.sheets)
                      DropdownMenuItem(
                        value: s.name,
                        child: Text('${s.name} (${s.rowCount} строк)'),
                      ),
                  ],
                  onChanged: (sn) {
                    if (sn == null) return;
                    final nextSheet = side.fileInfo!.sheets
                        .firstWhere((s) => s.name == sn);
                    widget.onSideChanged(
                      MatcherSideState.fromFile(
                        side.fileInfo!,
                        kind: side.kind,
                        sheet: nextSheet,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],

              // По умолчанию — одна понятная колонка адреса
              if (side.columnMode == 'single') ...[
                _columnDropdown(
                  label: 'Колонка с адресом',
                  value: cols.contains(side.addressColumn)
                      ? side.addressColumn
                      : (cols.isNotEmpty ? cols.first : null),
                  columns: cols,
                  onChanged: (c) =>
                      widget.onSideChanged(side.copyWith(addressColumn: c)),
                ),
                if (widget.isApartmentsMode) ...[
                  const SizedBox(height: 8),
                  _columnDropdown(
                    key: ValueKey(
                      'apt_col_${widget.isSource}_${side.apartmentColumn}_${cols.join("|")}',
                    ),
                    label: 'Колонка с номером квартиры',
                    value: cols.contains(side.apartmentColumn)
                        ? side.apartmentColumn
                        : null,
                    columns: cols,
                    nullable: true,
                    nullLabel: 'Авто (из текста адреса)',
                    onChanged: (c) => widget.onSideChanged(
                      side.copyWith(
                        apartmentColumn: c,
                        clearApartmentColumn: c == null,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 3, left: 2),
                    child: Text(
                      side.apartmentColumn == null
                          ? 'Если квартира указана внутри адреса («… д. 66 кв. 56»), оставьте «Авто».'
                          : 'Если в строке колонка пустая, номер квартиры автоматически возьмётся из текста адреса.',
                      style: TextStyle(
                        fontSize: 11,
                        color: onSurface.withAlpha(140),
                      ),
                    ),
                  ),
                ],
              ],

              // Компактный аккордеон «Собрать из нескольких колонок»
              if (cols.length > 1) ...[
                const SizedBox(height: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () =>
                      setState(() => _showMultiCols = !_showMultiCols),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 2,
                      vertical: 8,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(
                            _showMultiCols
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 19,
                            color: side.columnMode == 'multi'
                                ? (isDark
                                    ? const Color(0xFF93C5FD)
                                    : const Color(0xFF0052B4))
                                : subtitleInk,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            side.columnMode == 'multi'
                                ? 'Адрес собирается из нескольких колонок'
                                : 'Собрать адрес из нескольких колонок',
                            softWrap: true,
                            style: baseBody.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                              color: side.columnMode == 'multi'
                                  ? (isDark
                                      ? const Color(0xFF93C5FD)
                                      : const Color(0xFF0052B4))
                                  : subtitleInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showMultiCols) ...[
                  const SizedBox(height: 4),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      'Объединить город, улицу и дом из разных колонок',
                      softWrap: true,
                      style: baseBody.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        height: 1.32,
                        color: titleInk,
                      ),
                    ),
                    value: side.columnMode == 'multi',
                    onChanged: (v) => widget.onSideChanged(
                      side.copyWith(columnMode: v ? 'multi' : 'single'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (side.columnMode == 'multi') ...[
                    _columnDropdown(
                      label: 'Город / населённый пункт (необязательно)',
                      value: cols.contains(side.localityColumn)
                          ? side.localityColumn
                          : null,
                      columns: cols,
                      nullable: true,
                      onChanged: (c) => widget.onSideChanged(
                        side.copyWith(
                          localityColumn: c,
                          clearLocalityColumn: c == null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _columnDropdown(
                      label: 'Улица',
                      value: cols.contains(side.streetColumn)
                          ? side.streetColumn
                          : null,
                      columns: cols,
                      nullable: true,
                      onChanged: (c) => widget.onSideChanged(
                        side.copyWith(
                          streetColumn: c,
                          clearStreetColumn: c == null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _columnDropdown(
                      label: 'Дом / корпус',
                      value: cols.contains(side.houseColumn)
                          ? side.houseColumn
                          : null,
                      columns: cols,
                      nullable: true,
                      onChanged: (c) => widget.onSideChanged(
                        side.copyWith(
                          houseColumn: c,
                          clearHouseColumn: c == null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _columnDropdown(
                      label: 'Корпус (отдельная колонка)',
                      value: side.corpusColumn,
                      columns: cols,
                      nullable: true,
                      onChanged: (c) => widget.onSideChanged(
                        side.copyWith(corpusColumn: c, clearCorpusColumn: c == null),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _columnDropdown(
                      label: 'Строение (отдельная колонка)',
                      value: side.buildingColumn,
                      columns: cols,
                      nullable: true,
                      onChanged: (c) => widget.onSideChanged(
                        side.copyWith(buildingColumn: c, clearBuildingColumn: c == null),
                      ),
                    ),
                    const SizedBox(height: 10),
                    _columnDropdown(
                      label: 'Литера (отдельная колонка)',
                      value: side.letterColumn,
                      columns: cols,
                      nullable: true,
                      onChanged: (c) => widget.onSideChanged(
                        side.copyWith(letterColumn: c, clearLetterColumn: c == null),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (widget.isApartmentsMode) ...[
                      _columnDropdown(
                        label: 'Квартира / помещение',
                        value: cols.contains(side.apartmentColumn)
                            ? side.apartmentColumn
                            : null,
                        columns: cols,
                        nullable: true,
                        nullLabel: 'Авто (из текста адреса)',
                        onChanged: (c) => widget.onSideChanged(
                          side.copyWith(
                            apartmentColumn: c,
                            clearApartmentColumn: c == null,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                  _columnDropdown(
                    label: 'Колонка ФИАС (необязательно)',
                    value: cols.contains(side.fiasColumn)
                        ? side.fiasColumn
                        : null,
                    columns: cols,
                    nullable: true,
                    onChanged: (c) => widget.onSideChanged(
                      side.copyWith(
                        fiasColumn: c,
                        clearFiasColumn: c == null,
                      ),
                    ),
                  ),
                ],
              ],

              if (_showPreview && sheet.previewRows.isNotEmpty)
                _buildPreviewTable(
                  context,
                  cols.take(4).toList(),
                  sheet.previewRows,
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _columnDropdown({
    Key? key,
    required String label,
    required String? value,
    required List<String> columns,
    required ValueChanged<String?> onChanged,
    bool nullable = false,
    String nullLabel = '— Не указана —',
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isNarrow = MediaQuery.sizeOf(context).width < 380;
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final mutedValueInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final focusBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final valueStyle = baseBody.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: titleInk,
    );
    final nullStyle = baseBody.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      height: 1.3,
      color: mutedValueInk,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          softWrap: true,
          style: baseBody.copyWith(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            height: 1.3,
            color: labelInk,
          ),
        ),
        const SizedBox(height: 5),
        DropdownButtonFormField<String?>(
          key: key ?? ValueKey('col_${label}_${value}_${columns.join("|")}'),
          isExpanded: true,
          isDense: false,
          itemHeight: null,
          initialValue: value,
          iconEnabledColor: labelInk,
          style: valueStyle,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: fieldFill,
            contentPadding: EdgeInsets.symmetric(
              horizontal: isNarrow ? 10 : 12,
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
              borderSide: BorderSide(color: focusBorder, width: 1.5),
            ),
          ),
          selectedItemBuilder: (menuCtx) => [
            if (nullable)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    nullLabel,
                    softWrap: true,
                    style: nullStyle,
                  ),
                ),
              ),
            for (final c in columns)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(
                    c,
                    softWrap: true,
                    style: valueStyle,
                  ),
                ),
              ),
          ],
          items: [
            if (nullable)
              DropdownMenuItem<String?>(
                value: null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    nullLabel,
                    softWrap: true,
                    style: nullStyle,
                  ),
                ),
              ),
            for (final c in columns)
              DropdownMenuItem<String?>(
                value: c,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    c,
                    softWrap: true,
                    style: valueStyle,
                  ),
                ),
              ),
          ],
          onChanged: onChanged,
        ),
      ],
    );
  }

  Widget _buildPreviewTable(
    BuildContext context,
    List<String> cols,
    List<Map<String, dynamic>> rows,
  ) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 28,
          dataRowMinHeight: 24,
          dataRowMaxHeight: 32,
          columnSpacing: 14,
          horizontalMargin: 6,
          columns: [
            for (final c in cols)
              DataColumn(
                label: Text(
                  c,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
          rows: [
            for (final r in rows.take(4))
              DataRow(
                cells: [
                  for (final c in cols)
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(
                          '${r[c] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Шторка / диалог «⚙ Настройки и словарь»:
/// убирает с главного экрана все сложные настройки (ИИ / Ollama, DaData,
/// словарь сокращений и сохранённые правила улиц) без потери функций.
class AlgorithmSettingsSheet extends StatefulWidget {
  final TextEditingController dadataKeyCtrl;
  final TextEditingController dadataSecretCtrl;
  final TextEditingController maxCallsCtrl;
  final String dadataMode;
  final ValueChanged<String> onDaDataModeChanged;
  final bool useDadata;
  final ValueChanged<bool> onUseDaDataChanged;
  final bool dadataKeysSavedLocally;
  final bool hasUnsavedDaDataChanges;
  final bool testingDaData;
  final bool? dadataTestOk;
  final String? dadataTestMessage;
  final Future<void> Function() onSaveDaData;
  final Future<void> Function() onTestDaData;
  final Future<void> Function() onDeleteDaData;

  final TextEditingController llmUrlCtrl;
  final TextEditingController llmModelCtrl;
  final TextEditingController llmKeyCtrl;
  final bool useLlm;
  final ValueChanged<bool> onUseLlmChanged;
  final bool llmKeySavedLocally;
  final bool llmServerConfigured;
  final bool hasUnsavedLlmChanges;
  final bool testingLlm;
  final bool? llmTestOk;
  final String? llmTestMessage;
  final List<String> llmAvailableModels;
  final Future<void> Function() onSaveLlm;
  final Future<void> Function() onTestLlm;
  final Future<void> Function() onDeleteLlm;

  final bool llmConsentGranted;
  final bool dadataConsentGranted;
  final Future<void> Function(String provider)? onRevokeAiConsent;

  final bool useLearnedRules;
  final ValueChanged<bool> onUseLearnedRulesChanged;
  final MatcherRulesData? rulesData;
  final bool loadingRules;
  final Future<void> Function() onReloadRules;
  final Future<void> Function(String abbr, String expansion) onAddAbbreviation;
  final Future<void> Function(String abbr) onDeleteAbbreviation;
  final Future<void> Function(int ruleId) onDeleteStreetRule;

  /// Обновляет состояние родителя при перерисовке внутри шторки.
  final VoidCallback onParentChanged;

  const AlgorithmSettingsSheet({
    super.key,
    required this.dadataKeyCtrl,
    required this.dadataSecretCtrl,
    required this.maxCallsCtrl,
    required this.dadataMode,
    required this.onDaDataModeChanged,
    required this.useDadata,
    required this.onUseDaDataChanged,
    required this.dadataKeysSavedLocally,
    required this.hasUnsavedDaDataChanges,
    required this.testingDaData,
    required this.dadataTestOk,
    required this.dadataTestMessage,
    required this.onSaveDaData,
    required this.onTestDaData,
    required this.onDeleteDaData,
    required this.llmUrlCtrl,
    required this.llmModelCtrl,
    required this.llmKeyCtrl,
    required this.useLlm,
    required this.onUseLlmChanged,
    required this.llmKeySavedLocally,
    required this.llmServerConfigured,
    required this.hasUnsavedLlmChanges,
    required this.testingLlm,
    required this.llmTestOk,
    required this.llmTestMessage,
    required this.llmAvailableModels,
    required this.onSaveLlm,
    required this.onTestLlm,
    required this.onDeleteLlm,
    this.llmConsentGranted = false,
    this.dadataConsentGranted = false,
    this.onRevokeAiConsent,
    required this.useLearnedRules,
    required this.onUseLearnedRulesChanged,
    required this.rulesData,
    required this.loadingRules,
    required this.onReloadRules,
    required this.onAddAbbreviation,
    required this.onDeleteAbbreviation,
    required this.onDeleteStreetRule,
    required this.onParentChanged,
  });

  @override
  State<AlgorithmSettingsSheet> createState() => _AlgorithmSettingsSheetState();
}

class _AlgorithmSettingsSheetState extends State<AlgorithmSettingsSheet> {
  int _section = 0; // 0 = Подключения (ИИ и DaData), 1 = Словарь и правила
  bool _showDaDataKey = false;
  bool _showDaDataSecret = false;
  bool _showLlmKey = false;
  bool _showBuiltInAbbrs = false;
  final TextEditingController _abbrCtrl = TextEditingController();
  final TextEditingController _expCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    for (final c in [
      widget.dadataKeyCtrl,
      widget.dadataSecretCtrl,
      widget.maxCallsCtrl,
      widget.llmUrlCtrl,
      widget.llmModelCtrl,
      widget.llmKeyCtrl,
    ]) {
      c.addListener(_refresh);
    }
  }

  void _refresh() {
    if (!mounted) return;
    widget.onParentChanged();
    setState(() {});
  }

  @override
  void dispose() {
    for (final c in [
      widget.dadataKeyCtrl,
      widget.dadataSecretCtrl,
      widget.maxCallsCtrl,
      widget.llmUrlCtrl,
      widget.llmModelCtrl,
      widget.llmKeyCtrl,
    ]) {
      c.removeListener(_refresh);
    }
    _abbrCtrl.dispose();
    _expCtrl.dispose();
    super.dispose();
  }

  bool get _isRemoteBackend {
    final host = (Uri.tryParse(AppConstants.baseUrl)?.host ?? '').toLowerCase();
    return host.isNotEmpty && host != '127.0.0.1' && host != 'localhost';
  }

  bool _isLoopbackUrl(String url) {
    final low = url.trim().toLowerCase();
    return low.contains('127.0.0.1') || low.contains('localhost');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screenW = MediaQuery.sizeOf(context).width;
    final isNarrow = screenW < 380;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final subtitleInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final handleInk =
        isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8);
    final dividerColor =
        isDark ? const Color(0xFF28324A) : const Color(0xFFE2E8F0);
    final closeBg =
        isDark ? const Color(0xFF253047) : const Color(0xFFE2E8F0);
    final closeInk =
        isDark ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B);
    final iconBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final segSelectedBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final segIdleBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final segIdleFg =
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
    final segBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            isNarrow ? 12 : 16,
            10,
            isNarrow ? 10 : 14,
            10,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4.5,
                decoration: BoxDecoration(
                  color: handleInk,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.tune_rounded,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Настройки и словарь',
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
                          'Ключи хранятся только в защищённом хранилище этого устройства',
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 12.5,
                            height: 1.35,
                            color: subtitleInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Закрыть',
                    onPressed: () => Navigator.of(context).pop(),
                    style: IconButton.styleFrom(
                      backgroundColor: closeBg,
                      foregroundColor: closeInk,
                      minimumSize: const Size(36, 36),
                      padding: EdgeInsets.zero,
                    ),
                    icon: const Icon(Icons.close_rounded, size: 19),
                  ),
                ],
              ),
            ],
          ),
        ),
        Divider(height: 1, color: dividerColor),
        Padding(
          padding: EdgeInsets.fromLTRB(
            isNarrow ? 12 : 16,
            10,
            isNarrow ? 12 : 16,
            10,
          ),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return segSelectedBg;
                  }
                  return segIdleBg;
                }),
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return Colors.white;
                  }
                  return segIdleFg;
                }),
                side: WidgetStatePropertyAll(BorderSide(color: segBorder)),
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(
                    horizontal: isNarrow ? 6 : 12,
                    vertical: 8,
                  ),
                ),
                textStyle: WidgetStatePropertyAll(
                  baseLabel.copyWith(
                    fontSize: isNarrow ? 12.5 : 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
              ),
              segments: const [
                ButtonSegment(
                  value: 0,
                  icon: Icon(Icons.auto_awesome_outlined, size: 16),
                  label: Text(
                    'ИИ и DaData',
                    softWrap: true,
                    textAlign: TextAlign.center,
                  ),
                ),
                ButtonSegment(
                  value: 1,
                  icon: Icon(Icons.menu_book_outlined, size: 16),
                  label: Text(
                    'Словарь и правила',
                    softWrap: true,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
              selected: {_section},
              onSelectionChanged: (s) => setState(() => _section = s.first),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              isNarrow ? 12 : 16,
              4,
              isNarrow ? 12 : 16,
              24,
            ),
            children: _section == 0
                ? [_buildIntegrationsSection(context)]
                : [_buildRulesAndDictSection(context)],
          ),
        ),
      ],
    );
  }

  Widget _buildIntegrationsSection(BuildContext context) {
    final u = Uri.tryParse(AppConstants.baseUrl);
    final host = u?.host ?? 'standart.teploservis05.ru';
    final origin = (u != null && u.hasScheme && u.host.isNotEmpty)
        ? '${u.scheme}://${u.host}${u.hasPort ? ':${u.port}' : ''}'
        : 'https://standart.teploservis05.ru';
    final suggestedGateway = '$origin/ollama/v1';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Карточка 1: DaData ─────────────────────────────────────────────
        Builder(
          builder: (ctx) {
            final theme = Theme.of(ctx);
            final isDark = theme.brightness == Brightness.dark;
            final media = MediaQuery.of(ctx);
            final textScale = media.textScaler.scale(1.0);
            final isNarrow = media.size.width < 380;

            final titleInk =
                isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
            final labelInk =
                isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
            final hintInk =
                isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
            final fieldFill =
                isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
            final fieldBorder =
                isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
            final focusBorder =
                isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
            final actionBlue =
                isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
            final primaryBg =
                isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
            final disabledBg =
                isDark ? const Color(0xFF2D374B) : const Color(0xFFE2E8F0);
            final disabledFg =
                isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
            final deleteInk =
                isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
            final savedBg =
                isDark ? const Color(0xFF123124) : const Color(0xFFDCFCE7);
            final savedInk =
                isDark ? const Color(0xFF86EFAC) : const Color(0xFF14532D);

            final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
            final baseLabel = theme.textTheme.labelLarge ?? baseBody;
            final fieldLabelStyle = baseBody.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.3,
              color: labelInk,
            );
            final fieldInputStyle = baseBody.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.3,
              color: titleInk,
            );
            final fieldHintStyle = baseBody.copyWith(
              fontSize: 13,
              height: 1.3,
              color: hintInk,
            );

            InputDecoration buildDecoration({
              String? hintText,
              Widget? suffixIcon,
            }) {
              return InputDecoration(
                hintText: hintText,
                hintMaxLines: 2,
                hintStyle: fieldHintStyle,
                isDense: true,
                filled: true,
                fillColor: fieldFill,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: isNarrow ? 10 : 12,
                  vertical: 11,
                ),
                suffixIcon: suffixIcon,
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
                  borderSide: BorderSide(color: focusBorder, width: 1.5),
                ),
              );
            }

            const modeLabels = <String, String>{
              'suggest': 'suggest/address (бесплатный лимит 10 000/день)',
              'clean': 'clean/address (платный, 20 коп., нужен Secret Key)',
            };
            const modeValues = <String>['suggest', 'clean'];

            final tokenField = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DaData API Token (API-ключ)',
                  softWrap: true,
                  style: fieldLabelStyle,
                ),
                const SizedBox(height: 5),
                TextField(
                  key: const ValueKey('address_dadataKey'),
                  controller: widget.dadataKeyCtrl,
                  obscureText: !_showDaDataKey,
                  style: fieldInputStyle,
                  decoration: buildDecoration(
                    hintText: '40 символов после Token',
                    suffixIcon: IconButton(
                      tooltip: _showDaDataKey
                          ? 'Скрыть API-ключ'
                          : 'Показать API-ключ',
                      icon: Icon(
                        _showDaDataKey
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                        color: labelInk,
                      ),
                      onPressed: () =>
                          setState(() => _showDaDataKey = !_showDaDataKey),
                    ),
                  ),
                ),
              ],
            );

            final secretField = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DaData Secret Key (Секретный ключ)',
                  softWrap: true,
                  style: fieldLabelStyle,
                ),
                const SizedBox(height: 5),
                TextField(
                  key: const ValueKey('address_dadataSecret'),
                  controller: widget.dadataSecretCtrl,
                  obscureText: !_showDaDataSecret,
                  style: fieldInputStyle,
                  decoration: buildDecoration(
                    hintText: widget.dadataMode == 'suggest'
                        ? 'Не обязателен для suggest'
                        : 'Обязателен для clean/address',
                    suffixIcon: IconButton(
                      tooltip: _showDaDataSecret
                          ? 'Скрыть секретный ключ'
                          : 'Показать секретный ключ',
                      icon: Icon(
                        _showDaDataSecret
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                        color: labelInk,
                      ),
                      onPressed: () => setState(
                          () => _showDaDataSecret = !_showDaDataSecret),
                    ),
                  ),
                ),
              ],
            );

            final modeField = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Режим DaData',
                  softWrap: true,
                  style: fieldLabelStyle,
                ),
                const SizedBox(height: 5),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  isDense: false,
                  itemHeight: null,
                  initialValue: widget.dadataMode,
                  iconEnabledColor: labelInk,
                  style: fieldInputStyle,
                  decoration: buildDecoration(),
                  selectedItemBuilder: (menuCtx) => [
                    for (final code in modeValues)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          modeLabels[code]!,
                          softWrap: true,
                          style: fieldInputStyle,
                        ),
                      ),
                  ],
                  items: [
                    for (final code in modeValues)
                      DropdownMenuItem(
                        value: code,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            modeLabels[code]!,
                            softWrap: true,
                            style: fieldInputStyle,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      widget.onDaDataModeChanged(v);
                      setState(() {});
                    }
                  },
                ),
              ],
            );

            final limitField = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Лимит запросов',
                  softWrap: true,
                  style: fieldLabelStyle,
                ),
                const SizedBox(height: 5),
                TextField(
                  controller: widget.maxCallsCtrl,
                  keyboardType: TextInputType.number,
                  style: fieldInputStyle.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  decoration: buildDecoration(),
                ),
              ],
            );

            return IosGlassCard(
              padding: EdgeInsets.all(isNarrow ? 12 : 14),
              child: LayoutBuilder(
                builder: (boxCtx, constraints) {
                  final singleColumnKeys =
                      constraints.maxWidth < 520 * textScale;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Icon(
                                        Icons.place_outlined,
                                        size: 18,
                                        color: actionBlue,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '1. DaData — стандартизация адресов и ФИАС',
                                        softWrap: true,
                                        style: baseBody.copyWith(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                          height: 1.3,
                                          color: titleInk,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (widget.dadataKeysSavedLocally) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: savedBg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'Ключи DaData сохранены',
                                      softWrap: true,
                                      style: baseBody.copyWith(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: savedInk,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 5),
                                Text(
                                  'Вставьте ключи из личного кабинета DaData (префиксы Token / X-Secret обрежутся сами).',
                                  softWrap: true,
                                  style: baseBody.copyWith(
                                    fontSize: 12.5,
                                    height: 1.38,
                                    color: labelInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Switch.adaptive(
                            value: widget.useDadata,
                            onChanged: (v) {
                              widget.onUseDaDataChanged(v);
                              setState(() {});
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (singleColumnKeys) ...[
                        tokenField,
                        const SizedBox(height: 10),
                        secretField,
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: tokenField),
                            const SizedBox(width: 10),
                            Expanded(child: secretField),
                          ],
                        ),
                      const SizedBox(height: 10),
                      modeField,
                      const SizedBox(height: 10),
                      if (singleColumnKeys)
                        limitField
                      else
                        SizedBox(width: 220, child: limitField),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            key: const ValueKey('save_dadata_btn'),
                            style: FilledButton.styleFrom(
                              backgroundColor: primaryBg,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: disabledBg,
                              disabledForegroundColor: disabledFg,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              textStyle: baseLabel.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: widget.hasUnsavedDaDataChanges
                                ? () async {
                                    await widget.onSaveDaData();
                                    if (mounted) setState(() {});
                                  }
                                : null,
                            icon: Icon(
                              widget.hasUnsavedDaDataChanges
                                  ? Icons.save_outlined
                                  : Icons.check_rounded,
                              size: 17,
                            ),
                            label: const Text('Сохранить DaData'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('test_dadata_btn'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: actionBlue,
                              disabledForegroundColor: disabledFg,
                              side: BorderSide(color: fieldBorder),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              textStyle: baseLabel.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: widget.testingDaData
                                ? null
                                : () async {
                                    await widget.onTestDaData();
                                    if (mounted) setState(() {});
                                  },
                            icon: widget.testingDaData
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.wifi_tethering_rounded,
                                    size: 17,
                                  ),
                            label: const Text('Проверить DaData'),
                          ),
                          TextButton.icon(
                            key: const ValueKey('delete_dadata_btn'),
                            style: TextButton.styleFrom(
                              foregroundColor: deleteInk,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              textStyle: baseLabel.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: () async {
                              await widget.onDeleteDaData();
                              if (mounted) setState(() {});
                            },
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 17,
                              color: deleteInk,
                            ),
                            label: Text(
                              'Удалить DaData',
                              style: TextStyle(color: deleteInk),
                            ),
                          ),
                        ],
                      ),
                      if (widget.dadataTestMessage != null) ...[
                        const SizedBox(height: 8),
                        _statusBanner(
                          context,
                          ok: widget.dadataTestOk == true,
                          message: widget.dadataTestMessage!,
                        ),
                      ],
                    ],
                  );
                },
              ),
            );
          },
        ),
        const SizedBox(height: 14),

        // ── Карточка 2: Нейросеть (Ollama / OpenRouter) ───────────────────
        Builder(
          builder: (ctx) {
            final theme = Theme.of(ctx);
            final isDark = theme.brightness == Brightness.dark;
            final media = MediaQuery.of(ctx);
            final textScale = media.textScaler.scale(1.0);
            final isNarrow = media.size.width < 380;

            final titleInk =
                isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
            final labelInk =
                isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
            final hintInk =
                isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
            final fieldFill =
                isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
            final fieldBorder =
                isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
            final focusBorder =
                isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
            final actionBlue =
                isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
            final primaryBg =
                isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
            final disabledBg =
                isDark ? const Color(0xFF2D374B) : const Color(0xFFE2E8F0);
            final disabledFg =
                isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
            final deleteInk =
                isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
            final chipBg =
                isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
            final chipBorder =
                isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
            final warnBg =
                isDark ? const Color(0xFF332612) : const Color(0xFFFFFBEB);
            final warnBorder =
                isDark ? const Color(0xFFB45309) : const Color(0xFFD97706);
            final warnInk =
                isDark ? const Color(0xFFFEF3C7) : const Color(0xFF7C2D12);

            final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
            final baseLabel = theme.textTheme.labelLarge ?? baseBody;
            final fieldLabelStyle = baseBody.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.3,
              color: labelInk,
            );
            final fieldInputStyle = baseBody.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.3,
              color: titleInk,
            );
            final fieldHintStyle = baseBody.copyWith(
              fontSize: 13,
              height: 1.3,
              color: hintInk,
            );
            final chipTextStyle = baseBody.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              height: 1.3,
              color: titleInk,
            );

            InputDecoration buildDecoration({
              String? hintText,
              int hintMaxLines = 2,
              Widget? suffixIcon,
            }) {
              return InputDecoration(
                hintText: hintText,
                hintMaxLines: hintMaxLines,
                hintStyle: fieldHintStyle,
                isDense: true,
                filled: true,
                fillColor: fieldFill,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: isNarrow ? 10 : 12,
                  vertical: 11,
                ),
                suffixIcon: suffixIcon,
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
                  borderSide: BorderSide(color: focusBorder, width: 1.5),
                ),
              );
            }

            Widget buildPresetChip({
              required IconData icon,
              required String label,
              required VoidCallback onPressed,
            }) {
              return ActionChip(
                padding: EdgeInsets.zero,
                labelPadding: EdgeInsets.zero,
                backgroundColor: chipBg,
                side: BorderSide(color: chipBorder),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                label: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2, right: 6),
                        child: Icon(icon, size: 15, color: actionBlue),
                      ),
                      Flexible(
                        child: DefaultTextStyle(
                          style: chipTextStyle,
                          softWrap: true,
                          child: Text(
                            label,
                            softWrap: true,
                            style: chipTextStyle,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                onPressed: onPressed,
              );
            }

            final modelField = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Модель LLM',
                  softWrap: true,
                  style: fieldLabelStyle,
                ),
                const SizedBox(height: 5),
                TextField(
                  key: const ValueKey('address_llmModel'),
                  controller: widget.llmModelCtrl,
                  style: fieldInputStyle,
                  decoration: buildDecoration(hintText: 'qwen2.5:7b'),
                ),
              ],
            );

            final apiKeyField = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'API-ключ LLM',
                  softWrap: true,
                  style: fieldLabelStyle,
                ),
                const SizedBox(height: 5),
                TextField(
                  key: const ValueKey('address_llmKey'),
                  controller: widget.llmKeyCtrl,
                  obscureText: !_showLlmKey,
                  style: fieldInputStyle,
                  decoration: buildDecoration(
                    hintText: 'sk-ollama-...',
                    suffixIcon: IconButton(
                      tooltip: _showLlmKey
                          ? 'Скрыть API-ключ'
                          : 'Показать API-ключ',
                      icon: Icon(
                        _showLlmKey
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 18,
                        color: labelInk,
                      ),
                      onPressed: () =>
                          setState(() => _showLlmKey = !_showLlmKey),
                    ),
                  ),
                ),
              ],
            );

            return _integrationBox(
              ctx,
              icon: Icons.auto_awesome_outlined,
              title:
                  '2. Нейросеть — разбор спорных адресов (Ollama / OpenRouter)',
              subtitle:
                  'Укажите адрес OpenAI-совместимого сервера (/v1), модель и API-ключ.',
              badgeText: widget.llmKeySavedLocally
                  ? 'Ключ сохранён в защищённом хранилище устройства'
                  : (widget.llmServerConfigured ? 'Ключ задан на сервере' : null),
              badgeColor: widget.llmKeySavedLocally
                  ? (isDark
                      ? const Color(0xFF86EFAC)
                      : const Color(0xFF14532D))
                  : actionBlue,
              trailing: Switch.adaptive(
                value: widget.useLlm,
                onChanged: (v) {
                  widget.onUseLlmChanged(v);
                  setState(() {});
                },
              ),
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (_isRemoteBackend)
                      buildPresetChip(
                        icon: Icons.dns_outlined,
                        label: 'Ollama ($host)',
                        onPressed: () {
                          widget.llmUrlCtrl.text = suggestedGateway;
                          widget.llmModelCtrl.text = 'qwen2.5:7b';
                          setState(() {});
                        },
                      ),
                    if (defaultTargetPlatform != TargetPlatform.iOS &&
                        !kReleaseMode)
                      buildPresetChip(
                        icon: Icons.computer_rounded,
                        label: 'Локальная Ollama (127.0.0.1)',
                        onPressed: () {
                          widget.llmUrlCtrl.text =
                              'http://127.0.0.1:11435/ollama/v1';
                          widget.llmModelCtrl.text = 'qwen2.5:7b';
                          setState(() {});
                        },
                      ),
                    buildPresetChip(
                      icon: Icons.cloud_outlined,
                      label: 'OpenRouter (облако)',
                      onPressed: () {
                        widget.llmUrlCtrl.text = 'https://openrouter.ai/api/v1';
                        widget.llmModelCtrl.text = 'openai/gpt-4o-mini';
                        setState(() {});
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'URL сервера LLM',
                  softWrap: true,
                  style: fieldLabelStyle,
                ),
                const SizedBox(height: 5),
                TextField(
                  key: const ValueKey('address_llmUrl'),
                  controller: widget.llmUrlCtrl,
                  style: fieldInputStyle,
                  decoration: buildDecoration(
                    hintText: 'https://standart.teploservis05.ru/ollama/v1',
                    hintMaxLines: 4,
                  ),
                ),
                if (_isRemoteBackend &&
                    _isLoopbackUrl(widget.llmUrlCtrl.text)) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: warnBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: warnBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Приложение подключено к серверу $host — он не видит 127.0.0.1 этого ПК. Используйте шлюз $suggestedGateway.',
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                            color: warnInk,
                          ),
                        ),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: actionBlue,
                            side: BorderSide(color: fieldBorder),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () {
                            widget.llmUrlCtrl.text = suggestedGateway;
                            if (widget.llmModelCtrl.text.trim().isEmpty) {
                              widget.llmModelCtrl.text = 'qwen2.5:7b';
                            }
                            setState(() {});
                          },
                          icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                          label: Text(
                            'Подставить $suggestedGateway',
                            softWrap: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (rowCtx, constraints) {
                    final singleColumn = constraints.maxWidth < 500 * textScale;
                    if (singleColumn) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          modelField,
                          const SizedBox(height: 10),
                          apiKeyField,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: modelField),
                        const SizedBox(width: 10),
                        Expanded(child: apiKeyField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('save_llm_btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: primaryBg,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: disabledBg,
                        disabledForegroundColor: disabledFg,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: baseLabel.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: widget.hasUnsavedLlmChanges
                          ? () async {
                              await widget.onSaveLlm();
                              if (mounted) setState(() {});
                            }
                          : null,
                      icon: Icon(
                        widget.hasUnsavedLlmChanges
                            ? Icons.save_outlined
                            : Icons.check_rounded,
                        size: 17,
                      ),
                      label: const Text('Сохранить ключ'),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('test_llm_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: actionBlue,
                        disabledForegroundColor: disabledFg,
                        side: BorderSide(color: fieldBorder),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: baseLabel.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: widget.testingLlm
                          ? null
                          : () async {
                              await widget.onTestLlm();
                              if (mounted) setState(() {});
                            },
                      icon: widget.testingLlm
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.wifi_tethering_rounded, size: 17),
                      label: const Text(
                        'Проверить подключение',
                        softWrap: true,
                      ),
                    ),
                    TextButton.icon(
                      key: const ValueKey('delete_llm_btn'),
                      style: TextButton.styleFrom(
                        foregroundColor: deleteInk,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: baseLabel.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: () async {
                        await widget.onDeleteLlm();
                        if (mounted) setState(() {});
                      },
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 17,
                        color: deleteInk,
                      ),
                      label: Text(
                        'Удалить ключ',
                        style: TextStyle(color: deleteInk),
                      ),
                    ),
                  ],
                ),
                if (widget.llmTestMessage != null) ...[
                  const SizedBox(height: 8),
                  _statusBanner(
                    ctx,
                    ok: widget.llmTestOk == true,
                    message: widget.llmTestMessage!,
                    models: widget.llmAvailableModels,
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        _buildPrivacyConsentCard(context),
      ],
    );
  }

  Widget _buildPrivacyConsentCard(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = media.size.width < 380;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final bodyInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final accentInk =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final grantedInk =
        isDark ? const Color(0xFF4ADE80) : const Color(0xFF146C2E);
    final idleInk =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final revokeBg =
        isDark ? const Color(0xFF3A1A20) : const Color(0xFFFEF2F2);
    final revokeBorder =
        isDark ? const Color(0xFFEF4444) : const Color(0xFFDC2626);
    final revokeFg =
        isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B);
    final tileBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final tileBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;

    final llmRow = _buildConsentStatusRow(
      context,
      key: const ValueKey('revoke_llm_consent_btn'),
      label: 'Нейросеть (LLM)',
      granted: widget.llmConsentGranted,
      titleInk: titleInk,
      grantedInk: grantedInk,
      idleInk: idleInk,
      revokeBg: revokeBg,
      revokeBorder: revokeBorder,
      revokeFg: revokeFg,
      tileBg: tileBg,
      tileBorder: tileBorder,
      baseBody: baseBody,
      baseLabel: baseLabel,
      isNarrow: isNarrow,
      onRevoke: widget.onRevokeAiConsent == null
          ? null
          : () async {
              await widget.onRevokeAiConsent!('llm');
              if (mounted) setState(() {});
            },
    );

    final dadataRow = _buildConsentStatusRow(
      context,
      key: const ValueKey('revoke_dadata_consent_btn'),
      label: 'DaData API',
      granted: widget.dadataConsentGranted,
      titleInk: titleInk,
      grantedInk: grantedInk,
      idleInk: idleInk,
      revokeBg: revokeBg,
      revokeBorder: revokeBorder,
      revokeFg: revokeFg,
      tileBg: tileBg,
      tileBorder: tileBorder,
      baseBody: baseBody,
      baseLabel: baseLabel,
      isNarrow: isNarrow,
      onRevoke: widget.onRevokeAiConsent == null
          ? null
          : () async {
              await widget.onRevokeAiConsent!('dadata');
              if (mounted) setState(() {});
            },
    );

    return IosGlassCard(
      padding: EdgeInsets.all(isNarrow ? 12 : 14),
      child: LayoutBuilder(
        builder: (boxCtx, constraints) {
          final singleColumn = constraints.maxWidth < 520 * textScale;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.privacy_tip_outlined,
                      size: 18,
                      color: accentInk,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Согласие на передачу данных (ИИ и DaData)',
                      softWrap: true,
                      style: baseBody.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        height: 1.3,
                        color: titleInk,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Передаются только спорные адреса при ручном запуске проверки. Согласие можно отозвать в любой момент.',
                softWrap: true,
                style: baseBody.copyWith(
                  fontSize: 12.5,
                  height: 1.38,
                  color: bodyInk,
                ),
              ),
              const SizedBox(height: 12),
              if (singleColumn) ...[
                llmRow,
                const SizedBox(height: 10),
                dadataRow,
              ] else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: llmRow),
                      const SizedBox(width: 10),
                      Expanded(child: dadataRow),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildConsentStatusRow(
    BuildContext context, {
    required Key key,
    required String label,
    required bool granted,
    required Color titleInk,
    required Color grantedInk,
    required Color idleInk,
    required Color revokeBg,
    required Color revokeBorder,
    required Color revokeFg,
    required Color tileBg,
    required Color tileBorder,
    required TextStyle baseBody,
    required TextStyle baseLabel,
    required bool isNarrow,
    required Future<void> Function()? onRevoke,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isNarrow ? 10 : 12),
      decoration: BoxDecoration(
        color: tileBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tileBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  granted
                      ? Icons.check_circle_outline_rounded
                      : Icons.block_rounded,
                  size: 18,
                  color: granted ? grantedInk : idleInk,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$label: ${granted ? 'разрешено' : 'не выдано'}',
                  softWrap: true,
                  style: baseBody.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    color: titleInk,
                  ),
                ),
              ),
            ],
          ),
          if (granted && onRevoke != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              key: key,
              onPressed: onRevoke,
              style: OutlinedButton.styleFrom(
                foregroundColor: revokeFg,
                backgroundColor: revokeBg,
                side: BorderSide(color: revokeBorder),
                minimumSize: const Size(0, 44),
                tapTargetSize: MaterialTapTargetSize.padded,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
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
              child: const Text('Отозвать', softWrap: true),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRulesAndDictSection(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final textScale = media.textScaler.scale(1.0);
    final isNarrow = media.size.width < 380;
    final rules = widget.rulesData;

    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final mutedInk =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final rowBg =
        isDark ? const Color(0xFF1B2335) : const Color(0xFFF8FAFC);
    final rowBorder =
        isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final fieldFill =
        isDark ? const Color(0xFF252B3B) : const Color(0xFFF8FAFC);
    final fieldBorder =
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8);
    final focusBorder =
        isDark ? const Color(0xFF81C9FF) : const Color(0xFF0052B4);
    final actionBlue =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final primaryBtnBg =
        isDark ? const Color(0xFF1D4ED8) : const Color(0xFF0052B4);
    final deleteInk =
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);

    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();
    final baseLabel = theme.textTheme.labelLarge ?? baseBody;
    final fieldLabelStyle = baseBody.copyWith(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: labelInk,
    );
    final fieldInputStyle = baseBody.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.3,
      color: titleInk,
    );

    InputDecoration buildInputDecoration() {
      return InputDecoration(
        isDense: true,
        filled: true,
        fillColor: fieldFill,
        contentPadding: EdgeInsets.symmetric(
          horizontal: isNarrow ? 10 : 12,
          vertical: 11,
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
          borderSide: BorderSide(color: focusBorder, width: 1.5),
        ),
      );
    }

    final abbrField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Сокращение (напр. буйн)',
          softWrap: true,
          style: fieldLabelStyle,
        ),
        const SizedBox(height: 5),
        TextField(
          controller: _abbrCtrl,
          style: fieldInputStyle,
          decoration: buildInputDecoration(),
        ),
      ],
    );

    final expField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Полное название (напр. буйнакского)',
          softWrap: true,
          style: fieldLabelStyle,
        ),
        const SizedBox(height: 5),
        TextField(
          controller: _expCtrl,
          style: fieldInputStyle,
          decoration: buildInputDecoration(),
        ),
      ],
    );

    final addButton = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: primaryBtnBg,
        foregroundColor: Colors.white,
        minimumSize: Size(isNarrow ? double.infinity : 0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        textStyle: baseLabel.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      onPressed: () async {
        final a = _abbrCtrl.text.trim();
        final e = _expCtrl.text.trim();
        if (a.isEmpty || e.isEmpty) return;
        await widget.onAddAbbreviation(a, e);
        _abbrCtrl.clear();
        _expCtrl.clear();
        if (mounted) setState(() {});
      },
      child: const Text('Добавить'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IosGlassCard(
          padding: EdgeInsets.all(isNarrow ? 12 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      'Сохранённые правила улиц',
                      softWrap: true,
                      style: baseBody.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        height: 1.25,
                        color: titleInk,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Обновить список',
                    color: labelInk,
                    icon: const Icon(Icons.refresh_rounded, size: 19),
                    onPressed: () async {
                      await widget.onReloadRules();
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  'Учитывать запомненные правила при сравнении',
                  softWrap: true,
                  style: baseBody.copyWith(
                    fontSize: 13.5,
                    height: 1.3,
                    color: titleInk,
                  ),
                ),
                value: widget.useLearnedRules,
                onChanged: (v) {
                  widget.onUseLearnedRulesChanged(v);
                  setState(() {});
                },
              ),
              const SizedBox(height: 8),
              if (widget.loadingRules)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if ((rules?.streetRules ?? const []).isEmpty)
                Text(
                  'Пока нет сохранённых правил. Когда вы нажмёте «Запомнить для всей улицы», соответствие появится здесь.',
                  softWrap: true,
                  style: baseBody.copyWith(
                    fontSize: 12.5,
                    height: 1.38,
                    color: labelInk,
                  ),
                )
              else
                for (final rule in rules!.streetRules)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: EdgeInsets.fromLTRB(
                      isNarrow ? 10 : 12,
                      8,
                      4,
                      8,
                    ),
                    decoration: BoxDecoration(
                      color: rowBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: rowBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.link_rounded,
                          size: 16,
                          color: mutedInk,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${rule.srcStreetKey}  →  ${rule.refStreetKey}',
                            softWrap: true,
                            style: baseBody.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                              color: titleInk,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 19,
                            color: deleteInk,
                          ),
                          tooltip: 'Удалить правило',
                          onPressed: () async {
                            await widget.onDeleteStreetRule(rule.id);
                            if (mounted) setState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        IosGlassCard(
          padding: EdgeInsets.all(isNarrow ? 12 : 14),
          child: LayoutBuilder(
            builder: (boxCtx, constraints) {
              final singleColumn = constraints.maxWidth < 520 * textScale;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Словарь сокращений',
                    softWrap: true,
                    style: baseBody.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      height: 1.25,
                      color: titleInk,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Помогает расшифровывать местные сокращения улиц до начала поиска.',
                    softWrap: true,
                    style: baseBody.copyWith(
                      fontSize: 12.5,
                      height: 1.38,
                      color: labelInk,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (singleColumn) ...[
                    abbrField,
                    const SizedBox(height: 10),
                    expField,
                    const SizedBox(height: 10),
                    SizedBox(width: double.infinity, child: addButton),
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(flex: 4, child: abbrField),
                        const SizedBox(width: 10),
                        Expanded(flex: 5, child: expField),
                        const SizedBox(width: 10),
                        addButton,
                      ],
                    ),
                  if ((rules?.customAbbreviations ?? const []).isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Добавленные вами',
                      softWrap: true,
                      style: baseBody.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        height: 1.3,
                        color: titleInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final ab in rules!.customAbbreviations)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: EdgeInsets.fromLTRB(
                          isNarrow ? 10 : 12,
                          8,
                          4,
                          8,
                        ),
                        decoration: BoxDecoration(
                          color: rowBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: rowBorder),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                '${ab.abbr}  →  ${ab.expansion}',
                                softWrap: true,
                                style: baseBody.copyWith(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  height: 1.35,
                                  color: titleInk,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: 'Удалить сокращение',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 36,
                              ),
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: deleteInk,
                              ),
                              onPressed: () async {
                                await widget.onDeleteAbbreviation(ab.abbr);
                                if (mounted) setState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                  if ((rules?.defaultAbbreviations ?? const {}).isNotEmpty) ...[
                    const SizedBox(height: 6),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: actionBlue,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 8,
                        ),
                        textStyle: baseLabel.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: () =>
                          setState(() => _showBuiltInAbbrs = !_showBuiltInAbbrs),
                      icon: Icon(
                        _showBuiltInAbbrs
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                      ),
                      label: Text(
                        'Встроенные сокращения (${rules!.defaultAbbreviations.length})',
                        softWrap: true,
                      ),
                    ),
                    if (_showBuiltInAbbrs) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final e in rules.defaultAbbreviations.entries)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                '${e.key} → ${e.value}',
                                style: baseBody.copyWith(
                                  fontSize: 12,
                                  color: titleInk,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _integrationBox(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    String? badgeText,
    Color? badgeColor,
    Widget? trailing,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isNarrow = MediaQuery.sizeOf(context).width < 380;
    final titleInk =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
    final labelInk =
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155);
    final actionBlue =
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF0052B4);
    final resolvedBadgeInk = badgeColor ??
        (isDark ? const Color(0xFF86EFAC) : const Color(0xFF14532D));
    final resolvedBadgeBg = resolvedBadgeInk == actionBlue
        ? (isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE))
        : (isDark ? const Color(0xFF123124) : const Color(0xFFDCFCE7));
    final baseBody = theme.textTheme.bodyMedium ?? const TextStyle();

    return IosGlassCard(
      padding: EdgeInsets.all(isNarrow ? 12 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(icon, size: 18, color: actionBlue),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            title,
                            softWrap: true,
                            style: baseBody.copyWith(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                              color: titleInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (badgeText != null && badgeText.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: resolvedBadgeBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          badgeText,
                          softWrap: true,
                          style: baseBody.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: resolvedBadgeInk,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Text(
                      subtitle,
                      softWrap: true,
                      style: baseBody.copyWith(
                        fontSize: 12.5,
                        height: 1.38,
                        color: labelInk,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing,
              ],
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _statusBanner(
    BuildContext context, {
    required bool ok,
    required String message,
    List<String> models = const [],
  }) {
    final color = ok ? AppTheme.green(context) : AppTheme.red(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                ok
                    ? Icons.check_circle_outline_rounded
                    : Icons.error_outline_rounded,
                size: 18,
                color: color,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          if (models.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final m in models.take(12))
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(m, style: const TextStyle(fontSize: 11.5)),
                    onPressed: () {
                      widget.llmModelCtrl.text = m;
                      setState(() {});
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
