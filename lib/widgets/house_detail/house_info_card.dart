import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/location_directory.dart';
import '../../models/location_models.dart';
import '../../utils/app_theme.dart';
import '../../utils/gis_dictionaries.dart';
import '../base_card.dart';
import '../ios_ui.dart';
import '../property_note.dart';
import '../../utils/gis_registry.dart';

/// Карточка «Информация о доме» в стиле iOS 27.2.1 Liquid Glass.
class HouseInfoCard extends StatelessWidget {
  final SavedLocationResponse location;
  final int? commissioningYear;
  final VoidCallback? onEdit;
  final bool showThermalServices;
  final Widget? management;

  const HouseInfoCard({
    super.key,
    required this.location,
    this.commissioningYear,
    this.onEdit,
    this.showThermalServices = true,
    this.management,
  });

  void _copy(BuildContext context, String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _formatArea(double value) {
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    final fixed = value.toStringAsFixed(2);
    return fixed.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  String _formatHeatLoad(double value) {
    final fixed = value.toStringAsFixed(3);
    final trimmed = fixed.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    return '$trimmed Гкал/ч';
  }

  String _formatIsoDate(String raw) {
    final parts = raw.split('T').first.split('-');
    if (parts.length != 3) return raw;
    return '${parts[2]}.${parts[1]}.${parts[0]}';
  }

  String? _stoveLabel(String? code) => const {
        'gas': 'Газовые',
        'electric': 'Электрические',
        'mixed': 'Смешанные',
      }[code];

  String? _housingLabel(String? code) => const {
        'privatized': 'Приватизированное',
        'municipal': 'Муниципальное',
        'departmental': 'Ведомственное',
      }[code];

  String? _formatNonliving(SavedLocationResponse loc) {
    final count = loc.nonlivingCount;
    final area = loc.nonlivingArea;
    final hasCount = count != null && count > 0;
    final hasArea = area != null && area > 0;
    if (hasCount && hasArea) return '$count (${_formatArea(area)} м²)';
    if (hasCount) return '$count';
    if (hasArea) return '${_formatArea(area)} м²';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = AppTheme.accent(context);
    final accentText = isDark ? const Color(0xFF54A8FF) : accent;
    final green = AppTheme.green(context);
    final orange = AppTheme.orange(context);
    final orangePill = isDark ? orange : const Color(0xFFC46200);
    final red = AppTheme.red(context);
    final glassBorder = AppTheme.glassBorder(context);
    final subtleFill = AppTheme.subtleFill(context);

    final registry = location.additionalData?['gis_registry'];
    final premisesSource = registry is Map
        ? gisRegistrySourceLabel(registry['premises_source'], registry['premises_date'])
        : null;

    final hasHotWater = showThermalServices && location.providesHotWater == true;
    final hasHeating = showThermalServices && location.providesHeating == true;
    final ukName = location.managementCompanyName?.trim() ?? '';
    final hasUk = ukName.isNotEmpty;
    final fiasHouse = location.fiasHouseGuid?.trim() ?? '';
    final hasFiasHouse = fiasHouse.isNotEmpty;
    final fiasAO = location.fiasAOGuid?.trim() ?? '';
    final hasFiasAO = fiasAO.isNotEmpty;
    final cadastral = location.cadastralNumber?.trim() ?? '';
    final hasCadastral = cadastral.isNotEmpty;
    final commissioning = location.commissioningDate?.trim() ?? '';
    final nonliving = _formatNonliving(location);
    final stoveLabel = _stoveLabel(location.stoveType);
    final housingLabel = _housingLabel(location.housingType);
    final heatLoadHeating =
        showThermalServices ? location.heatLoadHeatingGcalH : null;
    final heatLoadDhw = showThermalServices ? location.heatLoadDhwGcalH : null;

    // Порядок и названия характеристик совпадают с HouseFormDialog.
    final metrics = <_HouseMetric>[
      _HouseMetric(
        icon: Icons.square_foot_rounded,
        iconColor: accent,
        label: 'Площадь',
        value: location.totalArea != null
            ? '${_formatArea(location.totalArea!)} м²'
            : null,
      ),
      _HouseMetric(
        icon: Icons.layers_rounded,
        iconColor: AppTheme.systemIndigo,
        label: 'Этажей',
        value: location.floors?.toString(),
      ),
      if (location.entrancesCount != null && location.entrancesCount! > 0)
        _HouseMetric(
          icon: Icons.meeting_room_outlined,
          iconColor: AppTheme.systemIndigo,
          label: 'Подъездов',
          value: location.entrancesCount.toString(),
        ),
      _HouseMetric(
        icon: Icons.door_front_door_outlined,
        iconColor: orange,
        label: 'Квартир',
        value: location.rooms?.toString(),
      ),
      _HouseMetric(
        icon: Icons.people_outline_rounded,
        iconColor: accent,
        label: 'Жильцов',
        value: location.residentsCount?.toString(),
      ),
      if (nonliving != null)
        _HouseMetric(
          icon: Icons.storefront_rounded,
          iconColor: AppTheme.systemPink,
          label: 'Нежилых помещений',
          value: nonliving,
        ),
      _HouseMetric(
        icon: Icons.calendar_month_rounded,
        iconColor: AppTheme.systemMint,
        label: 'Год постройки',
        value: (location.yearBuilt ?? 0) > 0 ? location.yearBuilt.toString() : null,
      ),
      if (commissioning.isNotEmpty)
        _HouseMetric(
          icon: Icons.event_available_rounded,
          iconColor: green,
          label: 'Ввод в эксплуатацию',
          value: _formatIsoDate(commissioning),
        ),
      if (commissioningYear != null && !commissioning.startsWith('$commissioningYear-'))
        _HouseMetric(
          icon: Icons.event_available_rounded,
          iconColor: green,
          label: 'Год ввода по ГИС ЖКХ',
          value: commissioningYear.toString(),
        ),
      if (stoveLabel != null)
        _HouseMetric(
          icon: Icons.local_fire_department_rounded,
          iconColor: orange,
          label: 'Тип плит',
          value: stoveLabel,
        ),
      if (housingLabel != null)
        _HouseMetric(
          icon: Icons.home_rounded,
          iconColor: AppTheme.systemPurple,
          label: 'Тип жилья',
          value: housingLabel,
        ),
      if (heatLoadHeating != null && heatLoadHeating > 0)
        _HouseMetric(
          icon: Icons.whatshot_rounded,
          iconColor: orange,
          label: 'Нагрузка отопления',
          value: _formatHeatLoad(heatLoadHeating),
        ),
      if (heatLoadDhw != null && heatLoadDhw > 0)
        _HouseMetric(
          icon: Icons.hot_tub_rounded,
          iconColor: accent,
          label: 'Нагрузка ГВС',
          value: _formatHeatLoad(heatLoadDhw),
        ),
    ];

    final hasPoint = hasHouseCoordinates(location.latitude, location.longitude);
    final coordsDisplay =
        '${location.latitude.toStringAsFixed(6)}, ${location.longitude.toStringAsFixed(6)}';
    final coordsCopy =
        '${location.latitude.toStringAsFixed(7)}, ${location.longitude.toStringAsFixed(7)}';
    final zone = location.gisTimezone?.trim();
    final zoneName = gisTimezones.where((item) => item.id == zone).firstOrNull?.city;
    final gisFields = [
      (Icons.tag_rounded, 'ОКТМО', location.gisOktmo?.trim()),
      (Icons.schedule_rounded, 'Часовой пояс', zoneName ?? zone),
      (Icons.description_outlined, 'Статус обработки в ГИС ЖКХ', location.gisStatus?.trim()),
    ];

    return BaseCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Шапка карточки с подключёнными услугами
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final pills = Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (location.isOffBalance == true)
                      IosStatusPill(
                        label: 'Снят с баланса',
                        color: orangePill,
                        icon: Icons.domain_disabled_rounded,
                      ),
                    if (hasHotWater)
                      IosStatusPill(
                        label: 'ГВС',
                        color: accentText,
                        icon: Icons.water_drop_rounded,
                      ),
                    if (hasHeating)
                      IosStatusPill(
                        label: 'Отопление',
                        color: orangePill,
                        icon: Icons.local_fire_department_rounded,
                      ),
                    if (showThermalServices && !hasHotWater && !hasHeating)
                      IosStatusPill(
                        label: 'Услуги не указаны',
                        color: cs.onSurfaceVariant,
                      ),
                  ],
                );

                final titleRow = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IosSquircleIcon(
                      icon: Icons.apartment_rounded,
                      color: accent,
                      size: 32,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Информация о доме',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                  ],
                );

                if (constraints.maxWidth >= 380) {
                  return Row(
                    children: [
                      Expanded(child: titleRow),
                      const SizedBox(width: 8),
                      pills,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleRow,
                    const SizedBox(height: 10),
                    pills,
                  ],
                );
              },
            ),
          ),

          Divider(height: 0.75, thickness: 0.75, color: glassBorder),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Название / адрес дома + копирование
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'АДРЕС',
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            location.name,
                            style: TextStyle(
                              color: cs.onSurface,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IosCircleIconButton(
                      icon: Icons.copy_rounded,
                      tooltip: 'Скопировать адрес',
                      size: 34,
                      iconSize: 17,
                      onPressed: () =>
                          _copy(context, location.name, 'Адрес скопирован'),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        switch (resolveHouseBuildingKind(location)) {
                          HouseBuildingKind.mkd => Icons.apartment_rounded,
                          HouseBuildingKind.privateHouse =>
                            Icons.cottage_rounded,
                          HouseBuildingKind.block =>
                            Icons.holiday_village_rounded,
                          HouseBuildingKind.unknown => Icons.home_outlined,
                        },
                        size: 16,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        houseRegistryLabel(location),
                        semanticsLabel:
                            'Тип дома. ${houseRegistryLabel(location)}',
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
                if (premisesSource != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Помещения · $premisesSource',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
                if (management != null) ...[
                  const SizedBox(height: 10),
                  management!,
                ],
                PropertyNote(location.additionalData?['notes']),
                const SizedBox(height: 14),

                // Учитываем размер текста, чтобы подписи помещались при увеличении шрифта.
                LayoutBuilder(
                  builder: (ctx, constraints) {
                    final scale = MediaQuery.textScalerOf(ctx).scale(12) / 12;
                    final available = constraints.maxWidth / scale;
                    final cols = available >= 440 ? 3 : (available >= 250 ? 2 : 1);
                    const gap = 8.0;
                    final rows = <List<_HouseMetric>>[
                      for (var i = 0; i < metrics.length; i += cols)
                        metrics.sublist(
                          i,
                          i + cols > metrics.length ? metrics.length : i + cols,
                        ),
                    ];

                    return Column(
                      children: [
                        for (var r = 0; r < rows.length; r++) ...[
                          if (r > 0) const SizedBox(height: gap),
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var c = 0; c < rows[r].length; c++) ...[
                                  if (c > 0) const SizedBox(width: gap),
                                  Expanded(
                                    child: _MetricTile(
                                      metric: rows[r][c],
                                      hasValue: rows[r][c].value != null &&
                                          rows[r][c].value!.isNotEmpty,
                                      fill: subtleFill,
                                      borderColor: glassBorder,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),

                const SizedBox(height: 12),

                // Standalone previews without an authenticated registry.
                if (management == null) Container(
                  decoration: BoxDecoration(
                    color: subtleFill,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: glassBorder,
                      width: AppTheme.cardBorderWidth,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: hasUk
                          ? () => _copy(context, ukName, 'УК скопирована')
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            IosSquircleIcon(
                              icon: Icons.business_center_rounded,
                              color: green,
                              size: 28,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'УК / УО',
                                    style: TextStyle(
                                      color: cs.onSurfaceVariant,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    hasUk ? ukName : 'Не указана',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: hasUk
                                          ? cs.onSurface
                                          : cs.onSurfaceVariant,
                                      fontSize: 14.5,
                                      fontWeight: hasUk
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      fontStyle: hasUk
                                          ? FontStyle.normal
                                          : FontStyle.italic,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (hasUk) ...[
                              const SizedBox(width: 8),
                              Icon(
                                Icons.copy_rounded,
                                size: 16,
                                color: cs.onSurfaceVariant,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Технический блок: Координаты, кадастр и ФИАС
                Container(
                  decoration: BoxDecoration(
                    color: subtleFill,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: glassBorder,
                      width: AppTheme.cardBorderWidth,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _TechCopyRow(
                        icon: Icons.navigation_rounded,
                        iconColor: red,
                        label: 'Координаты',
                        value: hasPoint ? coordsDisplay : 'Не указаны',
                        isFilled: hasPoint,
                        monospace: hasPoint,
                        onTap: hasPoint
                            ? () => _copy(context, coordsCopy, 'Скопировано')
                            : null,
                      ),
                      if (hasCadastral) ...[
                        Divider(
                          height: 0.75,
                          thickness: 0.75,
                          indent: 38,
                          endIndent: 12,
                          color: glassBorder,
                        ),
                        _TechCopyRow(
                          icon: Icons.pin_rounded,
                          iconColor: AppTheme.systemMint,
                          label: 'Кадастровый номер',
                          value: cadastral,
                          isFilled: true,
                          monospace: true,
                          onTap: () => _copy(
                            context,
                            cadastral,
                            'Кадастровый номер скопирован',
                          ),
                        ),
                      ],
                      Divider(
                        height: 0.75,
                        thickness: 0.75,
                        indent: 38,
                        endIndent: 12,
                        color: glassBorder,
                      ),
                      _TechCopyRow(
                        icon: Icons.fingerprint_rounded,
                        iconColor: AppTheme.systemPurple,
                        label: 'ФИАС дом',
                        value: hasFiasHouse ? fiasHouse : 'Не указан',
                        isFilled: hasFiasHouse,
                        monospace: hasFiasHouse,
                        onTap: hasFiasHouse
                            ? () => _copy(context, fiasHouse, 'Скопировано')
                            : null,
                      ),
                      Divider(
                        height: 0.75,
                        thickness: 0.75,
                        indent: 38,
                        endIndent: 12,
                        color: glassBorder,
                      ),
                      _TechCopyRow(
                        icon: Icons.map_outlined,
                        iconColor: accent,
                        label: 'ФИАС адр. объект',
                        value: hasFiasAO ? fiasAO : 'Не указан',
                        isFilled: hasFiasAO,
                        monospace: hasFiasAO,
                        onTap: hasFiasAO
                            ? () => _copy(context, fiasAO, 'Скопировано')
                            : null,
                      ),
                      for (final (icon, label, value) in gisFields)
                        if (value != null && value.isNotEmpty) ...[
                          Divider(
                            height: 0.75,
                            thickness: 0.75,
                            indent: 38,
                            endIndent: 12,
                            color: glassBorder,
                          ),
                          _TechCopyRow(
                            icon: icon,
                            iconColor: accent,
                            label: label,
                            value: value,
                            isFilled: true,
                            onTap: () => _copy(context, value, 'Скопировано'),
                          ),
                        ],
                    ],
                  ),
                ),

                if (onEdit != null) ...[
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: const Text('Редактировать дом'),
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            accent.withAlpha(isDark ? 46 : 24),
                        foregroundColor: accentText,
                        minimumSize: const Size(0, 46),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: accent.withAlpha(isDark ? 82 : 55),
                            width: 0.75,
                          ),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.15,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HouseMetric {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String? value;

  const _HouseMetric({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });
}

class _MetricTile extends StatelessWidget {
  final _HouseMetric metric;
  final bool hasValue;
  final Color fill;
  final Color borderColor;

  const _MetricTile({
    required this.metric,
    required this.hasValue,
    required this.fill,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: borderColor,
          width: AppTheme.cardBorderWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1.5),
                  child: Icon(
                    metric.icon,
                    size: 14,
                    color: hasValue
                        ? metric.iconColor
                        : cs.onSurfaceVariant.withAlpha(185),
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    metric.label,
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 12,
                      height: 1.2,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              hasValue ? metric.value! : '—',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: hasValue ? cs.onSurface : cs.onSurfaceVariant,
                fontSize: 15,
                fontWeight: hasValue ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: -0.2,
                height: 1.2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TechCopyRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final bool isFilled;
  final bool monospace;
  final VoidCallback? onTap;

  const _TechCopyRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.isFilled,
    this.monospace = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    final inner = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 16,
            color: isFilled ? iconColor : cs.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isFilled ? cs.onSurface : cs.onSurfaceVariant,
                    fontSize: monospace ? 12.5 : 13.5,
                    fontFamily: monospace ? 'monospace' : null,
                    fontWeight: isFilled ? FontWeight.w500 : FontWeight.w400,
                    fontStyle: isFilled ? FontStyle.normal : FontStyle.italic,
                    fontFeatures: monospace
                        ? const [FontFeature.tabularFigures()]
                        : null,
                  ),
                ),
              ],
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 8),
            Icon(
              Icons.copy_rounded,
              size: 15,
              color: cs.onSurfaceVariant,
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return inner;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: inner),
    );
  }
}
