import 'package:flutter/material.dart';

import '../models/organization_models.dart';
import '../utils/app_theme.dart';
import '../utils/incident_types.dart';
import 'ios_ui.dart';

/// Выбор типа инцидента: две колонки — УК и ресурсоснабжение (или одна колонка
/// в зависимости от функции организации: Только УК / Только РСО / УК + РСО).
///
/// Прежний селектор был одним плоским списком из 22 строк, целиком про
/// ресурсоснабжение: типы УК (подъезд, лифт, кровля, уборка) в него не
/// попадали, и диспетчер УК каждый раз писал тип руками.
///
/// Открывается как лист снизу: [show] возвращает выбранный тип или
/// `null`, если оператор закрыл окно. «Свой вариант» тоже возвращается
/// строкой — вызывающему не нужно знать, откуда взялся тип.
class IncidentTypePicker extends StatefulWidget {
  /// Уже выбранный тип — подсвечивается в списке.
  final String? selected;

  /// Функция текущей организации — определяет видимые колонки каталога:
  /// - [OrganizationFunction.uk]   → только типы УК;
  /// - [OrganizationFunction.rso]  → только типы РСО;
  /// - [OrganizationFunction.both] → обе колонки.
  final OrganizationFunction organizationFunction;

  const IncidentTypePicker({
    super.key,
    this.selected,
    this.organizationFunction = OrganizationFunction.both,
  });

  /// Показывает селектор. Возвращает тип или `null`.
  static Future<String?> show(
    BuildContext context, {
    String? selected,
    OrganizationFunction organizationFunction = OrganizationFunction.both,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.sheetCornerRadius)),
      ),
      builder: (_) => IncidentTypePicker(
        selected: selected,
        organizationFunction: organizationFunction,
      ),
    );
  }

  @override
  State<IncidentTypePicker> createState() => _IncidentTypePickerState();
}

class _IncidentTypePickerState extends State<IncidentTypePicker>
    with SingleTickerProviderStateMixin {
  TabController? _tabs;
  final _search = TextEditingController();
  String _query = '';

  bool get _showBothTabs =>
      widget.organizationFunction == OrganizationFunction.both;

  List<IncidentTypeGroup> get _visibleGroups => switch (widget.organizationFunction) {
        OrganizationFunction.uk => IncidentTypeCatalog.managementGroups,
        OrganizationFunction.rso => IncidentTypeCatalog.resourceGroups,
        OrganizationFunction.both => [
            ...IncidentTypeCatalog.resourceGroups,
            ...IncidentTypeCatalog.managementGroups,
          ],
      };

  @override
  void initState() {
    super.initState();
    if (_showBothTabs) {
      // Открываем на той вкладке, откуда пришёл уже выбранный тип: иначе
      // при правке инцидента УК оператор попадал бы на чужую колонку.
      final isManagement = IncidentTypeCatalog.managementGroups
          .any((g) => g.types.contains(widget.selected));
      _tabs = TabController(
        length: 2,
        initialIndex: isManagement ? 1 : 0,
        vsync: this,
      );
    }
    _search.addListener(() => setState(() => _query = _search.text.trim()));
  }

  @override
  void dispose() {
    _tabs?.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final width = media.size.width;
    final textScale = media.textScaler.scale(1.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final narrowLarge = width < 420 && textScale > 1.15;
    // 85% экрана: список длинный, но лист не должен закрывать всё.
    final height = media.size.height * 0.85;

    return SafeArea(
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            _buildHeader(context, narrowLarge: narrowLarge),
            Padding(
              padding: EdgeInsets.fromLTRB(16, narrowLarge ? 8 : 12, 16, 10),
              child: _buildSearchField(context, isDark: isDark),
            ),
            // При поиске вкладки не нужны; при режиме Только УК / Только РСО
            // сразу показываем список доступной зоны без лишней вкладки.
            if (_query.isEmpty) ...[
              if (_showBothTabs && _tabs != null) ...[
                _buildTabSelector(
                  context,
                  isDark: isDark,
                  stacked: narrowLarge,
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _groupList(IncidentTypeCatalog.resourceGroups),
                      _groupList(IncidentTypeCatalog.managementGroups),
                    ],
                  ),
                ),
              ] else
                Expanded(child: _groupList(_visibleGroups)),
            ] else
              Expanded(child: _searchResults()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, {required bool narrowLarge}) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final customButton = TextButton.icon(
      onPressed: _askCustom,
      style: TextButton.styleFrom(
        padding: EdgeInsets.symmetric(
          horizontal: narrowLarge ? 6 : 10,
          vertical: 6,
        ),
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: const Icon(Icons.edit_outlined, size: 16),
      label: Text(
        'Свой',
        style: theme.textTheme.labelLarge?.copyWith(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppTheme.accent(context),
        ),
      ),
    );

    if (!narrowLarge) {
      return IosSheetHeader(
        title: 'Тип инцидента',
        titleMaxLines: 2,
        icon: Icons.warning_amber_rounded,
        iconColor: AppTheme.orange(context),
        actions: [customButton],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: onSurface.withAlpha(55),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 10, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              IosSquircleIcon(
                icon: Icons.warning_amber_rounded,
                color: AppTheme.orange(context),
                size: 32,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Тип инцидента',
                  maxLines: 2,
                  softWrap: true,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    letterSpacing: -0.25,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              customButton,
              const SizedBox(width: 4),
              IosCircleIconButton(
                icon: Icons.close_rounded,
                tooltip: 'Закрыть',
                size: 32,
                iconSize: 18,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
        Divider(height: 0.75, thickness: 0.75, color: onSurface.withAlpha(24)),
      ],
    );
  }

  Widget _buildSearchField(BuildContext context, {required bool isDark}) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final hintColor = isDark
        ? const Color(0xFFB8C2D1)
        : const Color(0xFF4B5565);
    final fillColor = isDark
        ? Colors.white.withAlpha(18)
        : Colors.white;
    final borderColor = isDark
        ? Colors.white.withAlpha(56)
        : const Color(0xFFC5CCD6);
    final hasText = _query.isNotEmpty;

    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(AppTheme.pillCornerRadius),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: AppTheme.cardShadow(context),
      ),
      child: TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        textAlignVertical: TextAlignVertical.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: onSurface,
          fontSize: 14.5,
        ),
        decoration: InputDecoration(
          filled: false,
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          hintText: 'Поиск по типам...',
          hintStyle: theme.textTheme.bodyMedium?.copyWith(
            color: hintColor,
            fontSize: 14.5,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: hintColor,
            size: 20,
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 40,
            minHeight: 44,
          ),
          suffixIcon: hasText
              ? IconButton(
                  tooltip: 'Очистить',
                  icon: Icon(Icons.cancel_rounded, size: 18, color: hintColor),
                  onPressed: _search.clear,
                )
              : null,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
        ),
      ),
    );
  }

  Widget _buildTabSelector(
    BuildContext context, {
    required bool isDark,
    required bool stacked,
  }) {
    final tabs = _tabs!;
    final unselectedColor = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final selectedColor = isDark
        ? AppTheme.accent(context)
        : const Color(0xFF005FCC);

    if (stacked) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: ListenableBuilder(
          listenable: tabs,
          builder: (context, _) => IosSegmentedControl<int>(
            columns: 1,
            selected: tabs.index,
            unselectedTextColor: unselectedColor,
            segments: const {
              0: 'Ресурсоснабжение',
              1: 'Управляющая компания',
            },
            onChanged: (index) => tabs.animateTo(index),
          ),
        ),
      );
    }

    return TabBar(
      controller: tabs,
      labelColor: selectedColor,
      indicatorColor: selectedColor,
      unselectedLabelColor: unselectedColor,
      dividerColor: isDark
          ? Colors.white.withAlpha(26)
          : Colors.black.withAlpha(24),
      labelPadding: const EdgeInsets.symmetric(horizontal: 8),
      tabs: const [
        Tab(
          child: Text(
            'Ресурсоснабжение',
            textAlign: TextAlign.center,
            maxLines: 2,
            softWrap: true,
          ),
        ),
        Tab(
          child: Text(
            'Управляющая компания',
            textAlign: TextAlign.center,
            maxLines: 2,
            softWrap: true,
          ),
        ),
      ],
    );
  }

  Widget _groupList(List<IncidentTypeGroup> groups) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final headerColor = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        for (final group in groups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                Icon(group.icon, size: 16, color: headerColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    group.title.toUpperCase(),
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: headerColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final type in group.types) _typeTile(type),
        ],
      ],
    );
  }

  Widget _searchResults() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = isDark
        ? const Color(0xFFCBD5E1)
        : const Color(0xFF3E4554);
    final allowedTypes = [
      for (final g in _visibleGroups) ...g.types,
    ];
    final found = allowedTypes
        .where((t) => t.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    if (found.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Ничего не найдено',
                style: TextStyle(color: mutedColor),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                // Текст поиска уже описывает, что случилось — используем
                // его как заготовку своего типа.
                onPressed: () => _askCustom(initial: _query),
                icon: const Icon(Icons.add, size: 18),
                label: Text('Добавить «$_query»'),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [for (final type in found) _typeTile(type)],
    );
  }

  Widget _typeTile(String type) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final selected = widget.selected == type;
    final severity = IncidentTypeCatalog.suggestedSeverity(type);
    final accent = AppTheme.accent(context);
    final radioOffColor = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
    return ListTile(
      dense: true,
      leading: Icon(
        selected ? Icons.radio_button_checked : Icons.radio_button_off,
        size: 20,
        color: selected ? accent : radioOffColor,
      ),
      title: Text(
        type,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontSize: 14,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          color: selected ? accent : theme.colorScheme.onSurface,
        ),
      ),
      // Метка серьёзности: показывает, что форма подставит сама.
      trailing: severity == null ? null : _severityChip(severity),
      onTap: () => Navigator.pop(context, type),
    );
  }

  Widget _severityChip(String severity) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final (label, textColor, bgColor, borderColor) = switch (severity) {
      'critical' => isDark
          ? (
              'критичный',
              const Color(0xFFFF8A80),
              const Color(0xFFEF4444).withAlpha(46),
              const Color(0xFFF87171).withAlpha(115),
            )
          : (
              'критичный',
              const Color(0xFFB71C1C),
              const Color(0xFFFEE2E2),
              const Color(0xFFDC2626).withAlpha(90),
            ),
      'high' => isDark
          ? (
              'высокий',
              const Color(0xFFFDBA74),
              const Color(0xFFF97316).withAlpha(46),
              const Color(0xFFFB923C).withAlpha(115),
            )
          : (
              'высокий',
              const Color(0xFF9A4700),
              const Color(0xFFFFEDD5),
              const Color(0xFFD97706).withAlpha(110),
            ),
      'low' => isDark
          ? (
              'низкий',
              const Color(0xFF86EFAC),
              const Color(0xFF22C55E).withAlpha(42),
              const Color(0xFF4ADE80).withAlpha(110),
            )
          : (
              'низкий',
              const Color(0xFF166534),
              const Color(0xFFDCFCE7),
              const Color(0xFF16A34A).withAlpha(95),
            ),
      _ => isDark
          ? (
              'средний',
              const Color(0xFF93C5FD),
              const Color(0xFF3B82F6).withAlpha(46),
              const Color(0xFF60A5FA).withAlpha(115),
            )
          : (
              'средний',
              const Color(0xFF0055B8),
              const Color(0xFFDBEAFE),
              const Color(0xFF2563EB).withAlpha(95),
            ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor, width: 0.75),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          height: 1.15,
          color: textColor,
        ),
      ),
    );
  }

  Future<void> _askCustom({String? initial}) async {
    final field = GlobalKey<FormFieldState<String>>();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Свой тип инцидента'),
        content: TextFormField(
          key: field,
          initialValue: initial,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (text) => (text ?? '').trim().isEmpty ? 'Укажите тип инцидента' : null,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'Коротко: что случилось',
            errorMaxLines: 3,
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              final input = field.currentState;
              if (input != null && input.validate()) Navigator.pop(ctx, input.value!.trim());
            },
            child: const Text('Применить'),
          ),
        ],
      ),
    );
    if (value != null && value.isNotEmpty && mounted) {
      Navigator.pop(context, value);
    }
  }
}
