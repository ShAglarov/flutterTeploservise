import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/gis_details_models.dart';
import '../models/permission_key.dart';
import '../services/gis_details_service.dart';
import '../services/permission_service.dart';
import '../services/realtime_event_bus.dart';
import '../utils/app_theme.dart';
import '../utils/realtime_screen_mixin.dart';
import '../widgets/house_field_label.dart';
import '../widgets/ios_ui.dart';
import '../widgets/select_with_custom_input.dart';
import 'announcement_editor_screen.dart';
import 'entrance_assignment_screen.dart';
import 'gis_params_screen.dart';

/// Подъезды и лифты дома — листы «Подъезды», «Лифты» и «Информация о
/// лифтах» шаблона ГИС ЖКХ.
///
/// До этого экрана подъезды существовали только числом в карточке дома,
/// а лифтов не было вовсе, поэтому соответствующие листы шаблона
/// выгружались пустыми.
///
/// СВЯЗЬ ЛИСТОВ
///     Лифт портал привязывает к подъезду по НОМЕРУ подъезда (колонка B
///     обоих листов), а «Информация о лифтах» — ещё и по заводскому
///     номеру. Поэтому номер подъезда у лифта обязателен, и экран об
///     этом предупреждает прямо в карточке, а не после выгрузки.
class HouseStructureScreen extends ConsumerStatefulWidget {
  final int locationId;
  final String houseName;

  /// Этажность дома — подставляется новому подъезду: у подъездов
  /// многоквартирного дома она почти всегда одна и та же.
  final int? houseFloors;

  /// Год постройки дома. Портал отклоняет подъезд с годом МЕНЬШЕ года
  /// дома (SRV004047), поэтому экран предупреждает об этом при вводе.
  final int? houseYearBuilt;

  const HouseStructureScreen({
    super.key,
    required this.locationId,
    required this.houseName,
    this.houseFloors,
    this.houseYearBuilt,
  });

  @override
  ConsumerState<HouseStructureScreen> createState() =>
      _HouseStructureScreenState();
}

class _HouseStructureScreenState extends ConsumerState<HouseStructureScreen>
    with RealtimeScreenMixin<HouseStructureScreen> {
  List<Entrance> _entrances = [];
  List<Lift> _lifts = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    subscribeRealtime(
      {'gis_entrance', 'gis_lift', 'saved_location'},
      readsFromServer: true,
      onEvents: (_) => _load(silent: true),
      where: (e) =>
          e.action == RealtimeAction.reload ||
          e.locationId == widget.locationId ||
          e.parentId == widget.locationId ||
          e.affectsId(widget.locationId),
    );
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final service = ref.read(gisDetailsServiceProvider);
      final results = await Future.wait([
        service.getEntrances(widget.locationId),
        service.getLifts(widget.locationId),
      ]);
      _entrances = results[0] as List<Entrance>;
      _lifts = results[1] as List<Lift>;
      _error = null;
    } catch (e) {
      if (!silent || (_entrances.isEmpty && _lifts.isEmpty)) {
        _error = _message(e);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  String _message(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['detail'] != null) {
        final detail = data['detail'];
        // 422 от Pydantic приходит списком объектов — показываем текст,
        // а не «[{loc: ...}]», который оператору ничего не говорит.
        if (detail is List) {
          return detail
              .map((e) => e is Map ? '${e['msg'] ?? e}' : '$e')
              .join('; ');
        }
        return '$detail';
      }
      return error.message ?? 'Ошибка сети';
    }
    return '$error';
  }

  void _toast(String text, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? AppTheme.red(context) : AppTheme.green(context),
      duration: Duration(seconds: error ? 6 : 2),
    ));
  }

  /// Следующий свободный номер подъезда: номер уникален внутри дома,
  /// и подставлять занятый — значит гарантированно получить 409.
  String _nextEntranceNumber() {
    final used = _entrances.map((e) => e.number.trim()).toSet();
    for (var i = 1; i <= used.length + 1; i++) {
      if (!used.contains('$i')) return '$i';
    }
    return '${used.length + 1}';
  }

  Color _secondaryTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFD1D1D6) : const Color(0xFF3A3A44);
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 480;
    final secondary = _secondaryTextColor(context);
    final canAnnounce = ref.watch(permissionStateProvider)
        .hasPermission(PermissionKey.announcementCreate);
    void openAnnouncement() {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => AnnouncementEditorScreen(
          initialTargetType: 'location',
          initialLocationId: widget.locationId,
          initialLocationName: widget.houseName,
        ),
      ));
    }
    final liftsWithoutEntrance =
        _lifts.where((l) => l.entranceId == null).length;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        centerTitle: compact ? false : null,
        titleSpacing: compact ? 8 : 4,
        title: Padding(
          padding: EdgeInsets.only(right: compact ? 10 : 0),
          child: const Text(
            'Подъезды и лифты',
            maxLines: 2,
            style: TextStyle(fontSize: 17, height: 1.15),
          ),
        ),
        actions: [
          if (canAnnounce && !compact) ...[
            IosCircleIconButton(
              icon: Icons.campaign_rounded,
              iconColor: AppTheme.orange(context),
              tooltip: 'Объявление по дому',
              onPressed: openAnnouncement,
            ),
            const SizedBox(width: 6),
          ],
          IosCircleIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Обновить',
            onPressed: (_loading || _busy) ? null : _load,
          ),
          const SizedBox(width: 6),
          IosCirclePopupMenuButton<String>(
            icon: Icons.add_rounded,
            tooltip: 'Добавить',
            enabled: !_loading && !_busy,
            onSelected: (value) {
              switch (value) {
                case 'announcement':
                  openAnnouncement();
                  break;
                case 'entrance':
                  _editEntrance();
                  break;
                case 'lift':
                  _editLift();
                  break;
                case 'assignment':
                  _openAssignment();
                  break;
              }
            },
            itemBuilder: (ctx) => [
              if (canAnnounce && compact)
                const PopupMenuItem(value: 'announcement', child: Text('Объявление по дому')),
              PopupMenuItem(
                value: 'entrance',
                child: Row(
                  children: [
                    Icon(Icons.door_front_door_rounded,
                        size: 18, color: AppTheme.accent(ctx)),
                    const SizedBox(width: 10),
                    const Flexible(child: Text('Добавить подъезд')),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'lift',
                child: Row(
                  children: [
                    Icon(Icons.elevator_rounded,
                        size: 18, color: AppTheme.systemIndigo),
                    SizedBox(width: 10),
                    Flexible(child: Text('Добавить лифт')),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'assignment',
                child: Row(
                  children: [
                    Icon(Icons.format_list_numbered_rounded,
                        size: 18, color: AppTheme.green(ctx)),
                    const SizedBox(width: 10),
                    const Flexible(child: Text('Квартиры по подъездам')),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
        ],
        bottom: houseAddressBar(context, widget.houseName),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? LayoutBuilder(
                  builder: (ctx, box) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight),
                      child: IosEmptyState(
                        icon: Icons.error_outline_rounded,
                        iconColor: AppTheme.orange(context),
                        title: 'Ошибка загрузки',
                        subtitle: _error!,
                        subtitleColor: secondary,
                        action: FilledButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Повторить'),
                        ),
                      ),
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 900;
                      final hPad =
                          AppTheme.pageHorizontalPadding(constraints.maxWidth);

                      return IosAdaptiveBody(
                        maxWidth: 1120,
                        addDesktopPadding: false,
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 96),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (liftsWithoutEntrance > 0) ...[
                                _warningBanner(liftsWithoutEntrance),
                                const SizedBox(height: 14),
                              ],
                              if (isWide)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: _entrancesSection()),
                                    const SizedBox(width: 18),
                                    Expanded(child: _liftsSection()),
                                  ],
                                )
                              else ...[
                                _entrancesSection(),
                                const SizedBox(height: 20),
                                _liftsSection(),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }

  Widget _entrancesSection() {
    final accent = AppTheme.accent(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final secondary = _secondaryTextColor(context);
    final pillColor = isDark ? const Color(0xFF54A8FF) : accent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          title: 'Подъезды',
          count: _entrances.length,
          subtitle: 'Лист «Подъезды» шаблона ГИС ЖКХ',
          icon: Icons.door_front_door_rounded,
          color: accent,
          pillColor: pillColor,
          addTooltip: 'Добавить подъезд',
          showAddButton: _entrances.isNotEmpty,
          onAdd: () => _editEntrance(),
        ),
        if (_entrances.isEmpty)
          IosGlassCard(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 248),
              child: IosEmptyState(
                icon: Icons.door_front_door_rounded,
                iconColor: accent,
                title: 'Подъезды не заведены',
                subtitle: 'В выгрузку попадёт нумерация 1..N по количеству из '
                    'карточки дома.',
                subtitleColor: secondary,
                action: FilledButton.icon(
                  onPressed: _busy ? null : () => _editEntrance(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Добавить подъезд'),
                ),
              ),
            ),
          )
        else ...[
          for (final item in _entrances) ...[
            _entranceCard(item),
            const SizedBox(height: 8),
          ],
          _addButton('Добавить подъезд', () => _editEntrance()),
        ],
        const SizedBox(height: 10),
        // Подъезд КАЖДОЙ квартиры — отдельная колонка
        // листа «Жилые помещения»: без неё портал считает
        // квартиру помещением с отдельным входом. В доме
        // их сотня, поэтому распределяем диапазонами.
        IosGroupedSection(
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _busy ? null : _openAssignment,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: IosSquircleIcon(
                          icon: Icons.format_list_numbered_rounded,
                          color: AppTheme.green(context),
                          size: 32,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Квартиры по подъездам',
                              softWrap: true,
                              style: TextStyle(
                                color: cs.onSurface,
                                fontSize: 15.5,
                                height: 1.25,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.15,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Диапазоны квартир для листа «Жилые помещения»',
                              softWrap: true,
                              style: TextStyle(
                                color: secondary,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _liftsSection() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondary = _secondaryTextColor(context);
    final indigoPill =
        isDark ? const Color(0xFF9391FF) : const Color(0xFF4745C8);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          title: 'Лифты',
          count: _lifts.length,
          subtitle: 'Листы «Лифты» и «Информация о лифтах»',
          icon: Icons.elevator_rounded,
          color: AppTheme.systemIndigo,
          pillColor: indigoPill,
          addTooltip: 'Добавить лифт',
          showAddButton: _lifts.isNotEmpty,
          onAdd: () => _editLift(),
        ),
        if (_lifts.isEmpty)
          IosGlassCard(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 248),
              child: IosEmptyState(
                icon: Icons.elevator_rounded,
                iconColor: AppTheme.systemIndigo,
                title: 'Лифтов нет',
                subtitle: 'Лист «Лифты» шаблона ГИС ЖКХ останется пустым.',
                subtitleColor: secondary,
                action: FilledButton.icon(
                  onPressed: _busy ? null : () => _editLift(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Добавить лифт'),
                ),
              ),
            ),
          )
        else ...[
          for (final item in _lifts) ...[
            _liftCard(item),
            const SizedBox(height: 8),
          ],
          _addButton('Добавить лифт', () => _editLift()),
        ],
      ],
    );
  }

  Widget _warningBanner(int liftsWithoutEntrance) {
    final orange = AppTheme.orange(context);
    final cs = Theme.of(context).colorScheme;
    return IosGlassCard(
      padding: const EdgeInsets.all(14),
      tintColor: orange,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IosSquircleIcon(
            icon: Icons.warning_amber_rounded,
            color: orange,
            size: 34,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IosStatusPill(
                  label: 'Лифтов без подъезда: $liftsWithoutEntrance',
                  color: orange,
                  showDot: true,
                ),
                const SizedBox(height: 6),
                Text(
                  'Портал требует номер подъезда — такие строки он не примет.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.35,
                    color: cs.onSurface.withAlpha(200),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader({
    required String title,
    required int count,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color pillColor,
    required String addTooltip,
    required bool showAddButton,
    required VoidCallback onAdd,
  }) {
    final cs = Theme.of(context).colorScheme;
    final secondary = _secondaryTextColor(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 2, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: IosSquircleIcon(
              icon: icon,
              color: color,
              size: 30,
              iconSize: 17,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.25,
                        color: cs.onSurface,
                      ),
                    )),
                    const SizedBox(width: 8),
                    IosStatusPill(label: '$count', color: pillColor),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    color: secondary,
                  ),
                ),
              ],
            ),
          ),
          if (showAddButton)
            IosCircleIconButton(
              icon: Icons.add_rounded,
              tooltip: addTooltip,
              size: 32,
              iconSize: 18,
              onPressed: _busy ? null : onAdd,
            ),
        ],
      ),
    );
  }

  /// Экран распределения квартир по подъездам.
  void _openAssignment() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EntranceAssignmentScreen(
        locationId: widget.locationId,
        houseName: widget.houseName,
        entrances: _entrances,
      ),
    ));
  }

  Widget _addButton(String label, VoidCallback onTap,
          {IconData icon = Icons.add_rounded}) =>
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            icon: Icon(icon, size: 18),
            label: Text(label),
            onPressed: _busy ? null : onTap,
          ),
        ),
      );

  /// Кнопки карточки: «Расширенные сведения», «Дублировать» и «Удалить».
  ///
  /// Дублирование нужно, когда подъезды отличаются одним-двумя полями:
  /// в доме их бывает восемь, и заполнять каждый с нуля — лишняя работа.
  Widget _cardActions({
    required VoidCallback onDuplicate,
    required VoidCallback onDelete,
    VoidCallback? onParams,
  }) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onParams != null) ...[
            IosCircleIconButton(
              icon: Icons.tune_rounded,
              tooltip: 'Расширенные сведения',
              size: 32,
              iconSize: 17,
              onPressed: _busy ? null : onParams,
            ),
            const SizedBox(width: 6),
          ],
          IosCircleIconButton(
            icon: Icons.copy_all_rounded,
            tooltip: 'Дублировать',
            size: 32,
            iconSize: 17,
            onPressed: _busy ? null : onDuplicate,
          ),
          const SizedBox(width: 6),
          IosCircleIconButton(
            icon: Icons.delete_outline_rounded,
            tooltip: 'Удалить',
            iconColor: AppTheme.red(context),
            size: 32,
            iconSize: 17,
            onPressed: _busy ? null : onDelete,
          ),
        ],
      );

  Widget _entranceCard(Entrance item) {
    final cs = Theme.of(context).colorScheme;
    final accent = AppTheme.accent(context);
    final orange = AppTheme.orange(context);
    final yearBelowHouse = item.yearBuilt != null &&
        widget.houseYearBuilt != null &&
        item.yearBuilt! < widget.houseYearBuilt!;
    final liftCount = _lifts.where((l) => l.entranceId == item.id).length;

    final chips = <Widget>[
      if (item.floors != null) _metaChip('${item.floors} эт.', Icons.layers_rounded),
      if (item.yearBuilt != null)
        yearBelowHouse
            ? IosStatusPill(
                label: '${item.yearBuilt} г.',
                color: orange,
                icon: Icons.calendar_month_rounded,
              )
            : _metaChip('${item.yearBuilt} г.', Icons.calendar_month_rounded),
      if (!item.confirmed)
        IosStatusPill(
          label: 'не подтверждено',
          color: orange,
          icon: Icons.help_outline_rounded,
        ),
      _metaChip('лифтов $liftCount', Icons.elevator_rounded),
    ];

    return IosGlassCard(
      onTap: _busy ? null : () => _editEntrance(item),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IosSquircleIcon(
                icon: Icons.door_front_door_rounded,
                color: accent,
                size: 34,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Подъезд №${item.number}',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    color: cs.onSurface,
                  ),
                ),
              ),
              _cardActions(
                onDuplicate: () => _duplicateEntrance(item),
                onDelete: () => _deleteEntrance(item),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: chips),
          if (yearBelowHouse) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: orange.withAlpha(22),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: orange.withAlpha(65), width: 0.75),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, size: 15, color: orange),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Год подъезда меньше года дома (${widget.houseYearBuilt}) '
                      '— портал такую строку отклоняет, год не выгрузится.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: orange,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (item.gisStatus != null && item.gisStatus!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Divider(
              height: 0.75,
              thickness: 0.75,
              color: AppTheme.glassBorder(context),
            ),
            const SizedBox(height: 8),
            Text(
              'Статус портала: ${item.gisStatus}',
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withAlpha(135),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _liftCard(Lift item) {
    final cs = Theme.of(context).colorScheme;
    final orange = AppTheme.orange(context);
    final entrance =
        _entrances.where((e) => e.id == item.entranceId).firstOrNull;
    final chips = <Widget>[
      if ((item.liftType ?? '').isNotEmpty)
        _metaChip(item.liftType!, Icons.category_rounded),
      entrance != null
          ? _metaChip('подъезд ${entrance.number}', Icons.door_front_door_rounded)
          : IosStatusPill(
              label: 'подъезд не указан',
              color: orange,
              icon: Icons.warning_amber_rounded,
            ),
      if (item.serviceLifeUntil != null)
        _metaChip('до ${item.serviceLifeUntil} г.', Icons.event_busy_rounded),
    ];

    return IosGlassCard(
      onTap: _busy ? null : () => _editLift(item),
      padding: const EdgeInsets.all(14),
      tintColor: entrance == null ? orange : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IosSquircleIcon(
                icon: Icons.elevator_rounded,
                color: AppTheme.systemIndigo,
                size: 34,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '№ ${item.factoryNumber}',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    color: cs.onSurface,
                  ),
                ),
              ),
              _cardActions(
                onDuplicate: () => _duplicateLift(item),
                onDelete: () => _deleteLift(item),
                onParams: () => _openLiftParams(item),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: chips),
          if (item.gisStatus != null && item.gisStatus!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Divider(
              height: 0.75,
              thickness: 0.75,
              color: AppTheme.glassBorder(context),
            ),
            const SizedBox(height: 8),
            Text(
              'Статус портала: ${item.gisStatus}',
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurface.withAlpha(135),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metaChip(String text, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.subtleFill(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppTheme.glassBorder(context),
          width: 0.7,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: cs.onSurface.withAlpha(150)),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: cs.onSurface.withAlpha(205),
            ),
          ),
        ],
      ),
    );
  }

  void _openLiftParams(Lift item) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => GisParamsScreen(
        groupKey: 'lift_info',
        ownerType: 'lift',
        ownerId: item.id!,
        ownerTitle: 'Лифт ${item.factoryNumber}',
      ),
    ));
  }

  // ─────────────────────────── подъезды ───────────────────────────

  Future<void> _editEntrance([Entrance? item]) async {
    final result = await showDialog<Entrance>(
      context: context,
      builder: (ctx) => _EntranceDialog(
        initial: item,
        locationId: widget.locationId,
        defaultNumber: item == null ? _nextEntranceNumber() : null,
        defaultFloors: item == null ? widget.houseFloors : null,
        houseYearBuilt: widget.houseYearBuilt,
      ),
    );
    if (result == null) return;
    await _submit(() async {
      final service = ref.read(gisDetailsServiceProvider);
      if (item?.id == null) {
        await service.createEntrance(result);
      } else {
        await service.updateEntrance(item!.id!, result);
      }
    }, 'Подъезд сохранён');
  }

  /// Копия подъезда со следующим свободным номером.
  Future<void> _duplicateEntrance(Entrance item) async {
    final copy = Entrance(
      locationId: widget.locationId,
      number: _nextEntranceNumber(),
      floors: item.floors,
      yearBuilt: item.yearBuilt,
      confirmed: item.confirmed,
    );
    final result = await showDialog<Entrance>(
      context: context,
      builder: (ctx) => _EntranceDialog(
        initial: copy,
        locationId: widget.locationId,
        isCopy: true,
        houseYearBuilt: widget.houseYearBuilt,
      ),
    );
    if (result == null) return;
    await _submit(
      () => ref.read(gisDetailsServiceProvider).createEntrance(result),
      'Подъезд добавлен',
    );
  }

  Future<void> _deleteEntrance(Entrance item) async {
    final lifts = _lifts.where((l) => l.entranceId == item.id).length;
    final ok = await _confirm(
      'Удалить подъезд №${item.number}?',
      lifts > 0
          ? 'Вместе с ним удалятся лифты этого подъезда ($lifts) и их '
              'расширенные сведения.'
          : 'Подъезд исчезнет из листа «Подъезды» выгрузки.',
    );
    if (!ok) return;
    await _submit(
      () => ref.read(gisDetailsServiceProvider).deleteEntrance(item.id!),
      'Подъезд удалён',
    );
  }

  // ─────────────────────────── лифты ───────────────────────────

  Future<void> _editLift([Lift? item]) async {
    final result = await showDialog<Lift>(
      context: context,
      builder: (ctx) => _LiftDialog(
        initial: item,
        locationId: widget.locationId,
        entrances: _entrances,
      ),
    );
    if (result == null) return;
    await _submit(() async {
      final service = ref.read(gisDetailsServiceProvider);
      if (item?.id == null) {
        await service.createLift(result);
      } else {
        await service.updateLift(item!.id!, result);
      }
    }, 'Лифт сохранён');
  }

  /// Копия лифта. Заводской номер уникален в доме, поэтому он
  /// ОЧИЩАЕТСЯ: подставить «ЛФ-00123 (копия)» значило бы отправить в
  /// портал выдуманный номер.
  Future<void> _duplicateLift(Lift item) async {
    final copy = Lift(
      locationId: widget.locationId,
      entranceId: item.entranceId,
      factoryNumber: '',
      liftType: item.liftType,
      serviceLifeUntil: item.serviceLifeUntil,
    );
    final result = await showDialog<Lift>(
      context: context,
      builder: (ctx) => _LiftDialog(
        initial: copy,
        locationId: widget.locationId,
        entrances: _entrances,
        isCopy: true,
      ),
    );
    if (result == null) return;
    await _submit(
      () => ref.read(gisDetailsServiceProvider).createLift(result),
      'Лифт добавлен',
    );
  }

  Future<void> _deleteLift(Lift item) async {
    if (!await _confirm('Удалить лифт № ${item.factoryNumber}?',
        'Вместе с ним удалятся его расширенные сведения.')) {
      return;
    }
    await _submit(
      () => ref.read(gisDetailsServiceProvider).deleteLift(item.id!),
      'Лифт удалён',
    );
  }

  /// Общая обёртка над запросом: блокировка кнопок, перезагрузка списка
  /// и понятная ошибка вместо «[{loc: ...}]».
  Future<void> _submit(Future<void> Function() action, String success) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
      _toast(success);
    } catch (e) {
      _toast(_message(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String? detail) {
    return showIosConfirmDialog(
      context,
      title: title,
      message: detail ?? '',
      confirmLabel: 'Удалить',
      isDestructive: true,
      icon: Icons.delete_outline_rounded,
    );
  }
}

/// Диалог подъезда. Возвращает заполненный [Entrance] или null.
///
/// Отдельным виджетом, а не набором контроллеров в состоянии экрана:
/// так поля гарантированно освобождаются при закрытии, а проверка
/// обязательных значений живёт рядом с самими полями.
class _EntranceDialog extends StatefulWidget {
  final Entrance? initial;
  final int locationId;
  final String? defaultNumber;
  final int? defaultFloors;
  final int? houseYearBuilt;
  final bool isCopy;

  const _EntranceDialog({
    required this.initial,
    required this.locationId,
    this.defaultNumber,
    this.defaultFloors,
    this.houseYearBuilt,
    this.isCopy = false,
  });

  @override
  State<_EntranceDialog> createState() => _EntranceDialogState();
}

const _structureYearMin = 1600;
const _structureYearMax = 2200;

Future<({bool cleared, int? year})?> _showHouseYearPicker(
  BuildContext context, {
  required String title,
  required int? currentYear,
  int? fallbackYear,
}) {
  final nowYear = DateTime.now().year.clamp(
    _structureYearMin,
    _structureYearMax,
  );
  final seedYear = (currentYear != null &&
          currentYear >= _structureYearMin &&
          currentYear <= _structureYearMax)
      ? currentYear
      : ((fallbackYear != null &&
              fallbackYear >= _structureYearMin &&
              fallbackYear <= _structureYearMax)
          ? fallbackYear
          : nowYear);

  return showDialog<({bool cleared, int? year})>(
    context: context,
    builder: (dialogCtx) {
      final dialogTheme = Theme.of(dialogCtx);
      final media = MediaQuery.sizeOf(dialogCtx);
      final pickerHeight = (media.height * 0.45).clamp(140.0, 280.0);
      final pickerWidth = (media.width - 72).clamp(220.0, 320.0);

      return AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
        actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        title: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: dialogTheme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SizedBox(
          width: pickerWidth,
          height: pickerHeight,
          child: YearPicker(
            firstDate: DateTime(_structureYearMin),
            lastDate: DateTime(_structureYearMax),
            currentDate: DateTime(nowYear),
            selectedDate: DateTime(seedYear),
            onChanged: (date) => Navigator.of(
              dialogCtx,
            ).pop((cleared: false, year: date.year)),
          ),
        ),
        actions: [
          if (currentYear != null)
            TextButton(
              onPressed: () => Navigator.of(
                dialogCtx,
              ).pop((cleared: true, year: null)),
              child: const Text('Очистить'),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Отмена'),
          ),
        ],
      );
    },
  );
}

class _EntranceDialogState extends State<_EntranceDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _number;
  late final TextEditingController _floors;
  late final TextEditingController _year;
  late bool _confirmed;

  @override
  void initState() {
    super.initState();
    _number = TextEditingController(
        text: widget.initial?.number ?? widget.defaultNumber ?? '');
    _floors = TextEditingController(
        text: (widget.initial?.floors ?? widget.defaultFloors)?.toString() ??
            '');
    _year =
        TextEditingController(text: widget.initial?.yearBuilt?.toString() ?? '');
    _confirmed = widget.initial?.confirmed ?? true;
  }

  @override
  void dispose() {
    _number.dispose();
    _floors.dispose();
    _year.dispose();
    super.dispose();
  }

  Future<void> _pickYear() async {
    final result = await _showHouseYearPicker(
      context,
      title: 'Год постройки',
      currentYear: int.tryParse(_year.text.trim()),
      fallbackYear: widget.houseYearBuilt,
    );
    if (result == null || !mounted) return;
    setState(() {
      _year.text = result.cleared ? '' : '${result.year}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final orange = AppTheme.orange(context);
    final secondaryColor =
        isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
    final placeholderColor =
        isDark ? const Color(0xFFB4B4BC) : const Color(0xFF52525B);
    final warnText = isDark ? orange : const Color(0xFF994600);
    final yearText = _year.text.trim();
    final yearValue = int.tryParse(yearText);
    final yearBelowHouse = yearValue != null &&
        widget.houseYearBuilt != null &&
        yearValue < widget.houseYearBuilt!;

    final title = widget.isCopy
        ? 'Копия подъезда'
        : (widget.initial?.id == null ? 'Новый подъезд' : 'Подъезд');

    return IosDialogShell(
      maxWidth: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IosSheetHeader(
            showHandle: false,
            title: title,
            subtitle: 'ГИС ЖКХ · Подъезды',
            icon: Icons.door_front_door_rounded,
            iconColor: AppTheme.accent(context),
            onClose: () => Navigator.of(context).pop(),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: _number,
                      autofocus: true,
                      decoration: InputDecoration(
                        floatingLabelStyle: houseFieldLabel(context),
                        labelText: 'Номер подъезда *',
                        helperText:
                            'По этому номеру ГИС ЖКХ связывает лифты с подъездом.',
                        helperStyle: TextStyle(color: secondaryColor),
                        helperMaxLines: 3,
                      ),
                      validator: (v) => (v ?? '').trim().isEmpty
                          ? 'Укажите номер подъезда'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _floors,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      decoration: InputDecoration(
                        floatingLabelStyle: houseFieldLabel(context),
                        labelText: 'Этажность',
                        suffixText: 'эт.',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _year,
                      readOnly: true,
                      showCursor: false,
                      enableInteractiveSelection: false,
                      onTap: _pickYear,
                      decoration: InputDecoration(
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        floatingLabelStyle: houseFieldLabel(context),
                        labelText: 'Год постройки',
                        hintText: 'Выберите год',
                        hintStyle: TextStyle(color: placeholderColor),
                        suffixText: yearText.isNotEmpty ? 'год' : null,
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (yearText.isNotEmpty)
                              IconButton(
                                tooltip: 'Очистить',
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () =>
                                    setState(() => _year.clear()),
                              ),
                            IconButton(
                              tooltip: 'Выбрать год',
                              icon: const Icon(
                                Icons.calendar_today_rounded,
                                size: 18,
                              ),
                              onPressed: _pickYear,
                            ),
                          ],
                        ),
                        helperMaxLines: 3,
                        helperText: widget.houseYearBuilt == null
                            ? 'Необязательное поле · выбор года (1600–2200)'
                            : 'Не меньше года дома (${widget.houseYearBuilt}) · выбор года (1600–2200)',
                        helperStyle: TextStyle(
                          color: yearBelowHouse ? warnText : secondaryColor,
                        ),
                      ),
                      validator: (v) {
                        final year = int.tryParse((v ?? '').trim());
                        if (year == null) return null;
                        if (year < 1600 || year > 2200) {
                          return 'Год от 1600 до 2200';
                        }
                        return null;
                      },
                    ),
                    if (yearBelowHouse) ...[
                      const SizedBox(height: 10),
                      IosGlassCard(
                        borderRadius: AppTheme.fieldCornerRadius,
                        tintColor: orange,
                        padding: const EdgeInsets.all(10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.warning_amber_rounded,
                                size: 16, color: warnText),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Портал отклоняет подъезд с годом меньше года '
                                'дома (SRV004047). Такой год в выгрузку не '
                                'попадёт.',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.32,
                                  fontWeight: FontWeight.w500,
                                  color: warnText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    IosGlassCard(
                      borderRadius: AppTheme.fieldCornerRadius,
                      child: SwitchListTile.adaptive(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 4),
                        title: Text(
                          'Информация подтверждена',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: cs.onSurface,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Обязательное поле портала (колонка E листа '
                            '«Подъезды»)',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.32,
                              color: secondaryColor,
                            ),
                          ),
                        ),
                        value: _confirmed,
                        onChanged: (v) => setState(() => _confirmed = v),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Divider(
            height: 0.75,
            thickness: 0.75,
            color: AppTheme.glassBorder(context),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Отмена'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      if (!(_formKey.currentState?.validate() ?? false)) return;
                      Navigator.of(context).pop(Entrance(
                        locationId: widget.locationId,
                        number: _number.text.trim(),
                        floors: int.tryParse(_floors.text.trim()),
                        yearBuilt: int.tryParse(_year.text.trim()),
                        confirmed: _confirmed,
                      ));
                    },
                    child: const Text('Сохранить'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Диалог лифта.
class _LiftDialog extends StatefulWidget {
  final Lift? initial;
  final int locationId;
  final List<Entrance> entrances;
  final bool isCopy;

  const _LiftDialog({
    required this.initial,
    required this.locationId,
    required this.entrances,
    this.isCopy = false,
  });

  @override
  State<_LiftDialog> createState() => _LiftDialogState();
}

class _LiftDialogState extends State<_LiftDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _factory;
  late final TextEditingController _life;
  String? _liftType;
  int? _entranceId;

  /// Тип лифта — лист «Тип лифта» шаблона МКД (НСИ_ТипЛифта).
  static const _liftTypes = ['Пассажирский', 'Грузовой', 'Грузопассажирский'];

  @override
  void initState() {
    super.initState();
    _factory =
        TextEditingController(text: widget.initial?.factoryNumber ?? '');
    _life = TextEditingController(
        text: widget.initial?.serviceLifeUntil?.toString() ?? '');
    _liftType = widget.initial?.liftType;
    _entranceId = widget.initial?.entranceId ??
        // Единственный подъезд подставляем сам: номер подъезда у лифта
        // обязателен, и в доме с одним подъездом выбор очевиден.
        (widget.entrances.length == 1 ? widget.entrances.first.id : null);
  }

  @override
  void dispose() {
    _factory.dispose();
    _life.dispose();
    super.dispose();
  }

  Future<void> _pickLifeYear() async {
    final result = await _showHouseYearPicker(
      context,
      title: 'Эксплуатация до (год)',
      currentYear: int.tryParse(_life.text.trim()),
    );
    if (result == null || !mounted) return;
    setState(() {
      _life.text = result.cleared ? '' : '${result.year}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor =
        isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
    final placeholderColor =
        isDark ? const Color(0xFFB4B4BC) : const Color(0xFF52525B);
    final lifeText = _life.text.trim();
    final title = widget.isCopy
        ? 'Копия лифта'
        : (widget.initial?.id == null ? 'Новый лифт' : 'Лифт');

    return IosDialogShell(
      maxWidth: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IosSheetHeader(
            showHandle: false,
            title: title,
            subtitle: 'ГИС ЖКХ · Лифты',
            icon: Icons.elevator_rounded,
            iconColor: AppTheme.systemIndigo,
            onClose: () => Navigator.of(context).pop(),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextFormField(
                        controller: _factory,
                        autofocus: true,
                        decoration: InputDecoration(
                          floatingLabelStyle: houseFieldLabel(context),
                          labelText: 'Заводской номер *',
                          helperMaxLines: 3,
                          helperText: widget.isCopy
                              ? 'Укажите заводской номер другого лифта в этом доме.'
                              : 'По номеру ГИС ЖКХ находит сведения о лифте.',
                          helperStyle: TextStyle(color: secondaryColor),
                        ),
                        validator: (v) => (v ?? '').trim().isEmpty
                            ? 'Укажите заводской номер'
                            : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Тип лифта — строго из списка портала; «Свой вариант»
                    // внутри компонента на случай, если портал добавил новый
                    // тип раньше, чем обновился шаблон на сервере.
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: SelectWithCustomInput(
                        prominentStyle: true,
                        label: 'Тип лифта',
                        value: _liftType,
                        values: _liftTypes,
                        emptyLabel: 'Выбрать тип из справочника',
                        helperText:
                            'Лист «Тип лифта» шаблона МКД (3 варианта)',
                        onChanged: (v) => setState(() => _liftType = v),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: DropdownButtonFormField<int?>(
                        initialValue: _entranceId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          floatingLabelStyle: houseFieldLabel(context),
                          labelText: 'Подъезд',
                          isDense: true,
                          helperMaxLines: 3,
                          helperText: widget.entrances.isEmpty
                              ? 'Подъезды не заведены — сначала добавьте подъезд'
                              : 'Портал связывает лифт с подъездом по его номеру',
                          helperStyle: _entranceId == null
                              ? TextStyle(
                                  color: isDark
                                      ? AppTheme.orange(context)
                                      : const Color(0xFF994600),
                                )
                              : TextStyle(color: secondaryColor),
                        ),
                        items: [
                          const DropdownMenuItem(
                              value: null, child: Text('Не указан')),
                          for (final e in widget.entrances)
                            DropdownMenuItem(
                                value: e.id,
                                child: Text('Подъезд №${e.number}')),
                        ],
                        onChanged: (v) => setState(() => _entranceId = v),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextFormField(
                        controller: _life,
                        readOnly: true,
                        showCursor: false,
                        enableInteractiveSelection: false,
                        onTap: _pickLifeYear,
                        decoration: InputDecoration(
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          floatingLabelStyle: houseFieldLabel(context),
                          labelText: 'Эксплуатация до',
                          hintText: 'Выберите год',
                          hintStyle: TextStyle(color: placeholderColor),
                          suffixText: lifeText.isNotEmpty ? 'год' : null,
                          suffixIcon: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (lifeText.isNotEmpty)
                                IconButton(
                                  tooltip: 'Очистить',
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                  onPressed: () =>
                                      setState(() => _life.clear()),
                                ),
                              IconButton(
                                tooltip: 'Выбрать год',
                                icon: const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 18,
                                ),
                                onPressed: _pickLifeYear,
                              ),
                            ],
                          ),
                          helperMaxLines: 2,
                          helperText:
                              'Год окончания срока эксплуатации (1600–2200)',
                          helperStyle: TextStyle(color: secondaryColor),
                          isDense: true,
                        ),
                        validator: (v) {
                          final year = int.tryParse((v ?? '').trim());
                          if (year == null) return null;
                          if (year < 1600 || year > 2200) {
                            return 'Год от 1600 до 2200';
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Divider(
            height: 0.75,
            thickness: 0.75,
            color: AppTheme.glassBorder(context),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Отмена'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      if (!(_formKey.currentState?.validate() ?? false)) return;
                      Navigator.of(context).pop(Lift(
                        locationId: widget.locationId,
                        entranceId: _entranceId,
                        factoryNumber: _factory.text.trim(),
                        liftType: _liftType,
                        serviceLifeUntil: int.tryParse(_life.text.trim()),
                      ));
                    },
                    child: const Text('Сохранить'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
