/// Реестр «Приборы учёта и показания» (`MetersScreen`).
///
/// Вкладки:
/// - **ИПУ** (`scope=ipu`)
/// - **ОДПУ** (`scope=odpu`)
/// - **Поверка (N)** (`verification=due`)
/// - **ГИС: требуют действий (N)** (без номера ГИС / ошибка / dirty / archive_pending)
///
/// Поддерживает KPI-ленту, фильтры, поиск (debounce 300 мс), пагинацию,
/// мульти-выбор → «Выгрузить в ГИС выбранные», realtime-патчинг через
/// [RealtimeScreenMixin] + [RealtimeListPatcher].
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/offline_identity.dart';
import '../../models/meter_models.dart';
import '../../models/permission_key.dart';
import '../../providers/meter_providers.dart';
import '../../services/list_revalidation.dart';
import '../../services/meter_service.dart';
import '../../services/realtime_event_bus.dart';
import '../../services/permission_service.dart';
import '../../services/tenant_service.dart';
import '../../utils/app_theme.dart';
import '../../utils/network_errors.dart';
import '../../utils/offset_page.dart';
import '../../utils/realtime_list_patcher.dart';
import '../../utils/realtime_screen_mixin.dart';
import '../../utils/server_recovery.dart';
import '../../widgets/house_selection_dialog.dart';
import '../../widgets/incomplete_list_prompt.dart';
import '../../widgets/ios_ui.dart';
import '../../widgets/meters/meter_form_sheet.dart';
import '../../widgets/meters/meter_gis_exchange_sheet.dart';
import '../../widgets/meters/meter_help_sheet.dart';
import '../../widgets/meters/meter_reading_sheet.dart';
import '../../widgets/meters/meter_settings_dialog.dart';
import '../../widgets/meters/meter_verification_badge.dart';
import 'meter_bulk_readings_screen.dart';
import 'meter_detail_screen.dart';

class MetersScreen extends ConsumerStatefulWidget {
  final int initialTab;

  const MetersScreen({super.key, this.initialTab = 0});

  @override
  ConsumerState<MetersScreen> createState() => _MetersScreenState();
}

class _MetersScreenState extends ConsumerState<MetersScreen>
    with
        SingleTickerProviderStateMixin,
        RealtimeScreenMixin<MetersScreen>, ServerRecovery<MetersScreen> {
  late final TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _kpiScrollCtrl = ScrollController();
  Timer? _searchDebounce;

  var _page = const OffsetPage<MeterModel>();
  List<MeterModel> get _items => _page.items;
  int get _total => _page.total;
  bool _loading = true;
  bool _loadingMore = false;
  bool _pageUnavailable = false;
  String? _error;

  String _searchQuery = '';
  String? _filterResource;
  int? _filterLocationId;
  bool _includeArchived = false;
  String? _filterLocationName;

  bool _selectionMode = false;
  final Set<int> _selectedIds = {};

  static const int _pageSize = 50;
  ListRevalidation? _listRead;
  int _loadSeq = 0;
  bool _refreshing = false;

  void _accessChanged() {
    if (recoveryAccess) {
      ref.invalidate(meterStatsProvider);
      _load(reset: true);
      return;
    }
    ++_loadSeq;
    _listRead?.cancel();
    _searchDebounce?.cancel();
    setState(() {
      _page = const OffsetPage<MeterModel>();
      _selectedIds.clear();
      _selectionMode = false;
      _loading = _loadingMore = _refreshing = false;
    });
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 3),
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        _selectedIds.clear();
        _load(reset: true);
      }
    });

    subscribeRecovery(
      canRead: (rights) => rights.hasPermission(PermissionKey.meterRead),
      refresh: () {
        ref.invalidate(meterStatsProvider);
        if (_searchDebounce?.isActive != true) {
          _load(reset: true, silent: true, recovery: true);
        }
      },
    );
    ref.listenManual(tenantSessionProvider, (_, _) => _accessChanged());
    ref.listenManual(offlineIdentityProvider, (_, _) => _accessChanged());
    ref.listenManual(permissionStateProvider.select(
      (rights) => rights.hasPermission(PermissionKey.meterRead),
    ), (_, _) => _accessChanged());
    _load(reset: true);
    subscribeRealtime(
      const {'meter', 'meter_value', 'meter_settings', 'meter_gis_batch', 'saved_location', 'account'},
      readsFromServer: true,
      onEvents: (events) {
        if (!recoveryAccess) return;
        final onlyMeterEvents = !_refreshing && events.isNotEmpty &&
            events.every((e) => e.entityType == 'meter' && !e.isBulkReload);
        // Поиск по ЛС и жильцу выполняется на сервере. Событие может
        // содержать только номер прибора и привязки без полного адреса.
        if (onlyMeterEvents && _tabController.index < 2 && _searchQuery.isEmpty) {
          var current = _items;
          var patchedOk = true;
          final ids = current.map((m) => m.id).toSet();
          for (final ev in events) {
            // В первых двух вкладках сортировка фиксирована по id по убыванию.
            final data = ev.entityData;
            final location = data?['location_id'] ?? ev.locationId;
            final name = data?['location_name'];
            if (ev.action != RealtimeAction.delete &&
                location != null && (name is! String || name.trim().isEmpty)) {
              // Не заменяем полноценную строку неполной версией из WS.
              patchedOk = false;
              break;
            }
            final newId = ev.entityIdInt;
            final insert = ev.action == RealtimeAction.create &&
                ev.entityData?['resources'] is List && newId != null &&
                (_items.isEmpty || _items.length == _total || newId > _items.first.id);
            if ((!insert && !RealtimeListPatcher.canPatchWindow(ev, ids)) ||
                (ev.action == RealtimeAction.update && ev.entityData?['resources'] is! List)) {
              patchedOk = false;
              break;
            }
            final next = RealtimeListPatcher.apply<MeterModel>(
              current,
              ev,
              idOf: (m) => m.id,
              fromJson: (json) => MeterModel.fromJson(json),
              matchesFilter: _matchesCurrentTabFilter,
              sortBy: (a, b) => b.id.compareTo(a.id),
            );
            if (next == null) {
              patchedOk = false;
              break;
            }
            current = next;
          }
          if (patchedOk && mounted && (current.length >= _items.length || _total == _items.length)) {
            _listRead?.cancel();
            setState(() {
              _page = _page.patched(current);
              _selectedIds.removeWhere(
                (id) => !current.any((m) => m.id == id),
              );
            });
            return;
          }
        }
        _load(reset: true, silent: true);
      },
    );
  }

  @override
  void dispose() {
    _listRead?.cancel();
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _kpiScrollCtrl.dispose();
    _tabController.dispose();
    super.dispose();
  }

  bool _matchesCurrentTabFilter(MeterModel m) {
    if (!_includeArchived && !m.isActive) return false;
    if (_filterLocationId != null && m.locationId != _filterLocationId) {
      return false;
    }
    if (_filterResource != null &&
        !m.resources.any((r) => r.resource == _filterResource)) {
      return false;
    }
    if (_tabController.index == 0 && m.isOdpu) return false;
    if (_tabController.index == 1 && !m.isOdpu) return false;
    return true;
  }

  Future<void> _load({bool reset = false, bool silent = false, bool recovery = false}) async {
    if (!recoveryAccess) return;
    if (!reset && (_refreshing || _loading || _loadingMore || !_page.canLoadMore)) {
      return;
    }
    _listRead?.cancel();
    // Перечитывание нескольких страниц после события должно быть цельным.
    final refresh = _listRead = reset && !silent ? ListRevalidation() : null;
    final seq = ++_loadSeq;
    bool current() => recoveryAccess && seq == _loadSeq && (!recovery || recoveryAllowed);
    _refreshing = true;
    final target = _page.nextOffset;
    final offset = reset ? 0 : _page.nextOffset;

    if (!silent) {
      setState(() {
        _pageUnavailable = false;
        if (reset) {
          _loading = true;
          _error = null;
        } else {
          _loadingMore = true;
        }
      });
    }

    try {
      final svc = ref.read(meterServiceProvider);
      final tab = _tabController.index;
      Future<MeterListPage> loadPage(int start) => svc.listMeters(
        revalidation: start == 0 ? refresh : null,
        scope: switch (tab) { 0 => 'ipu', 1 => 'odpu', _ => null },
        status: tab == 2 || (tab < 2 && !_includeArchived) ? 'active' : null,
        verification: tab == 2 ? 'due' : null,
        gisNeedsAction: tab == 3 ? true : null,
        resource: _filterResource,
        locationId: _filterLocationId,
        query: _searchQuery,
        sortBy: tab == 2 ? 'next_verification_date' : 'id',
        sortDir: tab == 2 ? 'asc' : 'desc',
        limit: _pageSize,
        offset: start,
      );

      OffsetPage<MeterModel> merge(MeterListPage response) => _page.merge(
        response.items,
        serverTotal: response.total,
        idOf: (item) => item.id,
        reset: reset,
        localDelta: refresh?.localDelta ?? 0,
      );

      var next = merge(await loadPage(offset));
      while (current() && tab == _tabController.index &&
          silent && reset && next.canLoadMore && next.nextOffset < target) {
        final page = await loadPage(next.nextOffset);
        next = next.merge(
          page.items,
          serverTotal: page.total,
          idOf: (item) => item.id,
          reset: false,
        );
      }
      void apply(OffsetPage<MeterModel> result) {
        if (!current() || tab != _tabController.index) return;
        setState(() {
          _page = result;
          _pageUnavailable = false;
          _selectedIds.retainAll(_items.map((item) => item.id));
          _loading = false;
          _loadingMore = false;
          _error = null;
        });
      }

      apply(next);
      refresh?.listen((response) {
        apply(merge(MeterListPage.fromJson(response.data as Map<String, dynamic>)));
      });
    } catch (e) {
      if (!current()) return;
      final error = extractMeterError(e);
      setState(() {
        _loading = false;
        _loadingMore = false;
        // Отказ в доступе отменяет прежнюю выборку даже при фоновом чтении.
        if (error.statusCode == 401 || error.statusCode == 403) {
          _page = const OffsetPage<MeterModel>();
          _selectedIds.clear();
          _selectionMode = false;
          _error = error.message;
        } else if (!reset && isNetworkError(e)) {
          _pageUnavailable = true;
        } else if (!silent || _items.isEmpty) {
          _error = error.message;
        }
      });
    } finally {
      if (seq == _loadSeq) _refreshing = false;
    }
  }

  void _onSearchChanged(String val) {
    _listRead?.cancel();
    _searchDebounce?.cancel();
    ++_loadSeq;
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _searchQuery = val.trim());
      _load(reset: true);
    });
  }

  Future<void> _openCreateMeter() async {
    final defaultKind = _tabController.index == 1 ? 'collective' : 'individual';
    final created = await showMeterFormSheet(
      context,
      defaultLocationId: _filterLocationId,
      defaultMeterKind: defaultKind,
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Создан ПУ № ${created.serialNumber}'),
          backgroundColor: AppTheme.green(context),
        ),
      );
      ref.invalidate(meterStatsProvider);
      _load(reset: true, silent: true);
    }
  }

  Future<void> _openReading(MeterModel m) async {
    final saved = await showMeterReadingSheet(context, meter: m, source: 'api');
    if (saved != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Показание по ПУ № ${m.serialNumber} сохранено'),
          backgroundColor: AppTheme.green(context),
        ),
      );
      _load(reset: true, silent: true);
    }
  }

  void _openDetail(MeterModel m) {
    Navigator.of(context)
        .push(
      MaterialPageRoute<dynamic>(
        builder: (_) => MeterDetailScreen(meterId: m.id),
      ),
    )
        .then((_) {
      if (mounted) {
        ref.invalidate(meterStatsProvider);
        _load(reset: true, silent: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!recoveryAccess) {
      return Scaffold(
        appBar: AppBar(title: const Text('Приборы учёта')),
        body: const Center(child: Text('Нет доступа к приборам учёта')),
      );
    }
    final stats = ref.watch(meterStatsProvider).value ?? const MeterStatsModel();
    final perms = ref.watch(permissionStateProvider);
    final canWrite = perms.hasPermission(PermissionKey.meterWrite);
    final canReadings = perms.hasPermission(PermissionKey.meterReadings);
    final canGis = perms.hasPermission(PermissionKey.meterGisExchange);
    final canSettings = perms.hasPermission(PermissionKey.meterSettings);

    final size = MediaQuery.sizeOf(context);
    final compactBar = size.width < 660;
    final shortHeight = size.height <= 490;
    final showGuide = size.height > 620;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor = isDark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF44444C);

    return Scaffold(
      appBar: AppBar(
        centerTitle: compactBar ? false : null,
        titleSpacing: compactBar ? 8 : null,
        title: Text(
          compactBar ? 'Приборы учёта' : 'Приборы учёта и показания',
          style: compactBar ? const TextStyle(fontSize: 17, height: 1.15) : null,
          maxLines: compactBar ? 2 : 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (!compactBar) const MeterHelpButton(initialSection: MeterHelpSection.overview),
          IconButton(
            key: const Key('meters_open_bulk_btn'),
            tooltip: 'Ведомость показаний',
            visualDensity: compactBar ? VisualDensity.compact : null,
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MeterBulkReadingsScreen(
                  initialLocationId: _filterLocationId,
                ),
              ),
            ),
          ),
          if (!compactBar && canGis)
            IconButton(
              key: const Key('meters_open_gis_btn'),
              tooltip: 'Обмен с ГИС ЖКХ',
              visualDensity: compactBar ? VisualDensity.compact : null,
              icon: const Icon(Icons.cloud_sync_rounded),
              onPressed: () => showMeterGisExchangeSheet(
                context,
                initialLocationIds:
                    _filterLocationId != null ? [_filterLocationId!] : null,
              ),
            ),
          if (!compactBar && canSettings)
            IconButton(
              key: const Key('meters_open_settings_btn'),
              tooltip: 'Настройки ПУ',
              visualDensity: compactBar ? VisualDensity.compact : null,
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => showMeterSettingsDialog(context),
            ),
          if (canWrite)
            Padding(
              padding: EdgeInsets.only(right: compactBar ? 6 : 10),
              child: compactBar
                  ? IconButton.filled(
                      key: const Key('meters_add_btn'),
                      tooltip: 'Добавить прибор учёта',
                      visualDensity: VisualDensity.compact,
                      onPressed: _openCreateMeter,
                      icon: const Icon(Icons.add_rounded, size: 18),
                    )
                  : FilledButton.icon(
                      key: const Key('meters_add_btn'),
                      onPressed: _openCreateMeter,
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Добавить'),
                    ),
            ),
          if (compactBar && (canSettings || canGis || !showGuide))
            PopupMenuButton<String>(
              tooltip: 'Действия с приборами',
              onSelected: (action) {
                switch (action) {
                  case 'gis':
                    showMeterGisExchangeSheet(
                      context,
                      initialLocationIds: _filterLocationId != null ? [_filterLocationId!] : null,
                    );
                  case 'settings':
                    showMeterSettingsDialog(context);
                  case 'help':
                    showMeterHelpSheet(context);
                }
              },
              itemBuilder: (_) => [
                if (canGis)
                  const PopupMenuItem(
                    key: Key('meters_open_gis_btn'),
                    value: 'gis', child: Text('Обмен с ГИС ЖКХ'),
                  ),
                if (canSettings)
                  const PopupMenuItem(
                    key: Key('meters_open_settings_btn'),
                    value: 'settings', child: Text('Настройки ПУ'),
                  ),
                if (!showGuide) const PopupMenuItem(
                  key: Key('meter_help_btn'),
                  value: 'help', child: Text('Инструкция'),
                ),
              ],
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: !compactBar,
          unselectedLabelColor: secondaryColor,
          labelPadding: compactBar ? const EdgeInsets.symmetric(horizontal: 2) : null,
          labelStyle: compactBar ? const TextStyle(fontSize: 12) : null,
          tabs: [
            Tab(
              key: const Key('meters_tab_ipu'),
              text: compactBar ? 'ИПУ' : 'ИПУ (${stats.ipuActive})',
            ),
            Tab(
              key: const Key('meters_tab_odpu'),
              text: compactBar ? 'ОДПУ' : 'ОДПУ (${stats.odpuActive})',
            ),
            Tab(
              key: const Key('meters_tab_verification'),
              text: compactBar ? 'Поверка' : 'Поверка (${stats.verificationDue})',
            ),
            Tab(
              key: const Key('meters_tab_gis'),
              text: compactBar ? 'ГИС' : 'ГИС: действия (${stats.gisNeedsAction})',
            ),
          ],
        ),
      ),
      body: Center(
        child: IosAdaptiveBody(
          child: Column(
            children: [
              if (!shortHeight && (!_selectionMode || showGuide)) _buildKpiStrip(stats),
              if (!compactBar && showGuide)
                _buildTabGuideHint()
              else if (compactBar && showGuide)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(children: [
                    Expanded(child: Text(
                      switch (_tabController.index) {
                        0 => 'Индивидуальные счётчики (ИПУ) · ${stats.ipuActive}',
                        1 => 'Общедомовые счётчики (ОДПУ) · ${stats.odpuActive}',
                        2 => 'Требуют поверки · ${stats.verificationDue}',
                        _ => 'Требуют действий в ГИС · ${stats.gisNeedsAction}',
                      },
                      style: const TextStyle(fontSize: 12),
                    )),
                    const MeterHelpButton(compact: true),
                  ]),
                ),
              if (compactBar || shortHeight)
                _compactFilters(canGis, inline: shortHeight && !compactBar)
              else
                _buildFiltersBar(canGis),
              if (_selectionMode && _selectedIds.isNotEmpty)
                _buildSelectionBanner(canGis),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? SingleChildScrollView(child: IosEmptyState(
                            icon: Icons.error_outline_rounded,
                            iconColor: AppTheme.red(context),
                            title: 'Ошибка загрузки реестра',
                            subtitle: _error!,
                            subtitleColor: secondaryColor,
                            action: FilledButton(
                              onPressed: () => _load(reset: true),
                              child: const Text('Повторить'),
                            ),
                          ))
                        : _items.isEmpty && !_page.incomplete
                            ? SingleChildScrollView(child: IosEmptyState(
                                icon: Icons.speed_rounded,
                                iconColor: AppTheme.accent(context),
                                title: 'Приборы учёта не найдены',
                                subtitle:
                                    'Измените фильтры или добавьте новый прибор учёта',
                                subtitleColor: secondaryColor,
                                action: canWrite
                                    ? FilledButton.icon(
                                        onPressed: _openCreateMeter,
                                        icon: const Icon(Icons.add_rounded, size: 18),
                                        label: const Text('Добавить ПУ'),
                                      )
                                    : null,
                              ))
                            : RefreshIndicator(
                                onRefresh: () async {
                                  ref.invalidate(meterStatsProvider);
                                  await _load(reset: true);
                                },
                                child: ListView.separated(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    4,
                                    16,
                                    28,
                                  ),
                                  itemCount: _items.length +
                                      (_page.incomplete ? 1 : 0),
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 8),
                                  itemBuilder: (_, idx) {
                                    if (idx >= _items.length) {
                                      if (_page.stalled) {
                                        return IncompleteListPrompt(
                                          onRefresh: () => _load(reset: true),
                                        );
                                      }
                                      return Center(
                                        child: Padding(
                                          padding: const EdgeInsets.all(10),
                                          child: OutlinedButton(
                                            onPressed: _loadingMore
                                                ? null
                                                : () => _load(reset: false),
                                            child: Text(
                                              _loadingMore
                                                  ? 'Загрузка…'
                                                  : _pageUnavailable
                                                      ? 'Нет связи. Загрузить ещё раз'
                                                      : 'Загрузить ещё (${_total - _items.length})',
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    return _buildMeterCard(
                                      _items[idx],
                                      canReadings: canReadings,
                                      canGis: canGis,
                                    );
                                  },
                                ),
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpiStrip(MeterStatsModel stats) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final compact = MediaQuery.sizeOf(context).width < 420;
    final accent = AppTheme.accent(context);
    final green = AppTheme.green(context);
    final orange = AppTheme.orange(context);
    final red = AppTheme.red(context);
    final gap = compact ? 5.0 : 8.0;

    Color readableValueColor(Color color) {
      if (isDark) {
        return color == AppTheme.systemIndigo ? const Color(0xFF8E8CF0) : color;
      }
      return Color.lerp(color, Colors.black, 0.42)!;
    }

    Widget tile(String label, int value, Color color, VoidCallback onTap) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 7 : 11,
            vertical: compact ? 6 : 7,
          ),
          decoration: BoxDecoration(
            color: color.withAlpha(isDark ? 28 : 20),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: color.withAlpha(isDark ? 95 : 85),
              width: 0.75,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$value',
                style: TextStyle(
                  fontSize: compact ? 14 : 15,
                  fontWeight: FontWeight.w800,
                  color: readableValueColor(color),
                ),
              ),
              SizedBox(width: compact ? 4 : 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: compact ? 11.5 : 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RawScrollbar(
      controller: _kpiScrollCtrl,
      thumbVisibility: true,
      thickness: 3,
      radius: const Radius.circular(2),
      mainAxisMargin: compact ? 12 : 16,
      crossAxisMargin: 1,
      thumbColor: onSurface.withAlpha(isDark ? 90 : 72),
      child: SingleChildScrollView(
        controller: _kpiScrollCtrl,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(
          compact ? 12 : 16,
          10,
          compact ? 12 : 16,
          9,
        ),
        child: Row(
          children: [
            tile('Всего', stats.total, accent, () => _tabController.animateTo(0)),
            SizedBox(width: gap),
            tile('Активных', stats.active, green, () => _tabController.animateTo(0)),
            SizedBox(width: gap),
            tile(
              'Истекает',
              stats.verificationExpiring,
              orange,
              () => _tabController.animateTo(2),
            ),
            SizedBox(width: gap),
            tile(
              'Просрочено',
              stats.verificationExpired,
              red,
              () => _tabController.animateTo(2),
            ),
            SizedBox(width: gap),
            tile(
              'Без № ГИС',
              stats.withoutGisNumber,
              AppTheme.systemIndigo,
              () => _tabController.animateTo(3),
            ),
            SizedBox(width: gap),
            tile(
              'Ошибки ГИС',
              stats.gisError + stats.gisArchivePending,
              red,
              () => _tabController.animateTo(3),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabGuideHint() {
    final tabText = switch (_tabController.index) {
      0 =>
        'Индивидуальные счётчики (ИПУ): добавляйте новые кнопкой «+ Добавить», вносите показания по кнопке или через значок таблицы «Ведомость показаний».',
      1 =>
        'Общедомовые счётчики (ОДПУ): для выгрузки в ГИС ЖКХ обязательно заполните дату опломбирования изготовителем; сверка с ИПУ видна в «Ведомости показаний».',
      2 =>
        'Поверка: сверху показаны просроченные и истекающие счётчики. Оповестите жильцов и нажмите «Поверка» или «Заменить» в карточке прибора.',
      _ =>
        'ГИС: действия — счётчики без номера ГИС, с ошибкой портала или ожидающие ручной архивации в ЛК ГИС. Нажмите значок облака «Обмен с ГИС ЖКХ» вверху.',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
      child: Align(
        alignment: Alignment.centerLeft,
        child: MeterFieldHint(
          tabText,
          padding: EdgeInsets.zero,
        ),
      ),
    );
  }

  void _setHouse(int? id, String? name) {
    setState(() {
      _filterLocationId = id;
      _filterLocationName = name;
    });
    _load(reset: true);
  }

  Future<void> _editFilters() async {
    var house = _filterLocationId;
    var houseName = _filterLocationName;
    var resource = _filterResource;
    var archived = _includeArchived;
    final apply = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          title: const Text('Фильтры приборов'),
          content: SizedBox(
            width: 410,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HousePickerButton(
                  key: const Key('meters_location_filter'),
                  label: houseName ?? 'Все дома',
                  onSelected: (value) => update(() {
                    house = value.id;
                    houseName = value.name;
                  }),
                  onClear: house == null ? null : () => update(() {
                    house = null;
                    houseName = null;
                  }),
                ),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  ChoiceChip(
                    label: const Text('Все ресурсы'),
                    selected: resource == null,
                    onSelected: (_) => update(() => resource = null),
                  ),
                  for (final code in MeterUiHelper.resourceCodes)
                    ChoiceChip(
                      key: Key('meters_res_chip_$code'),
                      label: Text(MeterUiHelper.resourceShortLabel(code)),
                      selected: resource == code,
                      onSelected: (selected) => update(() => resource = selected ? code : null),
                    ),
                ]),
                if (_tabController.index < 2)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Включить архивные'),
                    value: archived,
                    onChanged: (v) => update(() => archived = v == true),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => update(() {
                house = null;
                resource = null;
                archived = false;
              }),
              child: const Text('Сбросить'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Применить')),
          ],
        ),
      ),
    );
    if (!mounted || apply != true) return;
    setState(() {
      _filterLocationId = house;
      _filterLocationName = houseName;
      _filterResource = resource;
      _includeArchived = archived;
    });
    _load(reset: true);
  }

  Widget _compactFilters(bool canGis, {required bool inline}) {
    final active = [
      if (_filterLocationId != null) _filterLocationName ?? 'Дом №$_filterLocationId',
      if (_filterResource != null) MeterUiHelper.resourceShortLabel(_filterResource!),
      if (_includeArchived && _tabController.index < 2) 'С архивными',
    ];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor = isDark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF44444C);
    final search = IosSearchBar(
      controller: _searchCtrl,
      hintText: 'Прибор, Л/С, ФИО, адрес',
      hintColor: secondaryColor,
      onChanged: _onSearchChanged,
    );
    final actions = Wrap(alignment: WrapAlignment.spaceBetween, children: [
      TextButton.icon(
        onPressed: _editFilters,
        icon: const Icon(Icons.tune, size: 17),
        label: Text(active.isEmpty ? 'Фильтры' : 'Фильтры (${active.length})'),
      ),
      if (canGis)
        TextButton.icon(
          key: const Key('meters_toggle_select_btn'),
          icon: Icon(_selectionMode ? Icons.close : Icons.checklist, size: 17),
          label: Text(_selectionMode ? 'Отмена' : 'Выбор для ГИС'),
          onPressed: () => setState(() {
            _selectionMode = !_selectionMode;
            if (!_selectionMode) _selectedIds.clear();
          }),
        ),
    ]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (inline)
          Row(children: [
            Expanded(child: search),
            const SizedBox(width: 8),
            actions,
          ])
        else ...[search, actions],
        if (active.isNotEmpty)
          Text(active.join(' · '), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _buildFiltersBar(bool canGis) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryColor = isDark
        ? const Color(0xFFD1D1D6)
        : const Color(0xFF44444C);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: IosSearchBar(
                  controller: _searchCtrl,
                  hintText: 'Поиск по № ПУ, Л/С, ФИО, адресу, № ГИС…',
                  hintColor: secondaryColor,
                  onChanged: _onSearchChanged,
                ),
              ),
              if (canGis) ...[
                const SizedBox(width: 8),
                IconButton.outlined(
                  key: const Key('meters_toggle_select_btn'),
                  tooltip: _selectionMode
                      ? 'Выйти из режима выбора'
                      : 'Выбрать ПУ для выгрузки в ГИС',
                  icon: Icon(
                    _selectionMode
                        ? Icons.check_box_rounded
                        : Icons.check_box_outline_blank_rounded,
                  ),
                  onPressed: () {
                    setState(() {
                      _selectionMode = !_selectionMode;
                      if (!_selectionMode) _selectedIds.clear();
                    });
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                SizedBox(
                  width: _filterLocationId == null ? 160 : 300,
                  child: HousePickerButton(
                    key: const Key('meters_location_filter'),
                    label: _filterLocationName ?? 'Все дома',
                    onSelected: (house) => _setHouse(house.id, house.name),
                    onClear: _filterLocationId == null ? null : () => _setHouse(null, null),
                  ),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Все ресурсы'),
                  selected: _filterResource == null,
                  onSelected: (_) {
                    setState(() => _filterResource = null);
                    _load(reset: true);
                  },
                ),
                const SizedBox(width: 6),
                for (final code in MeterUiHelper.resourceCodes) ...[
                  ChoiceChip(
                    key: Key('meters_res_chip_$code'),
                    label: Text(MeterUiHelper.resourceShortLabel(code)),
                    selected: _filterResource == code,
                    onSelected: (sel) {
                      setState(() => _filterResource = sel ? code : null);
                      _load(reset: true);
                    },
                  ),
                  const SizedBox(width: 6),
                ],
                if (_tabController.index < 2)
                  FilterChip(
                    label: const Text('Архивные'),
                    selected: _includeArchived,
                    onSelected: (v) {
                      setState(() => _includeArchived = v);
                      _load(reset: true);
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionBanner(bool canGis) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: IosGlassCard(
        tintColor: AppTheme.accent(context),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Выбрано приборов: ${_selectedIds.length}',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
            if (canGis) ...[
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.55,
                  ),
                  child: FilledButton.icon(
                    key: const Key('meters_export_selected_btn'),
                    onPressed: () => showMeterGisExchangeSheet(
                      context,
                      initialMeterIds: _selectedIds.toList(),
                    ),
                    icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                    label: Text(
                      MediaQuery.sizeOf(context).width < 660
                          ? 'В ГИС'
                          : 'Выгрузить в ГИС выбранные',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMeterCard(
    MeterModel m, {
    required bool canReadings,
    required bool canGis,
  }) {
    final res = m.primaryResource;
    final resCode = res?.resource ?? 'cold_water';
    final resColor = MeterUiHelper.resourceColor(resCode);
    final acc = m.primaryAccount;
    final selected = _selectedIds.contains(m.id);

    final latest = res?.latestValue;
    final readingSummary = latest != null
        ? '${latest.formatValuesSummary(tariffCount: m.tariffCount)} ${res?.shortUnit ?? ''} · ${MeterUiHelper.formatIsoDateRu(latest.readingDate)}'
        : (res?.baseValueT1 != null
            ? 'База: ${MeterUiHelper.displayNumber(res!.baseValueT1)} ${res.shortUnit}'
            : 'Нет показаний');

    final compact = MediaQuery.sizeOf(context).width < 660;
    final quickReading = !_selectionMode && canReadings && m.isActive
        ? FilledButton.tonal(
              key: Key('meters_quick_reading_${m.id}'),
              onPressed: () => _openReading(m),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Text('Показания'),
            ) : null;
    return IosGlassCard(
      key: Key('meters_card_${m.id}'),
      onTap: _selectionMode
          ? () {
              setState(() {
                if (selected) {
                  _selectedIds.remove(m.id);
                } else {
                  _selectedIds.add(m.id);
                }
              });
            }
          : () => _openDetail(m),
      onLongPress: canGis
          ? () {
              setState(() {
                _selectionMode = true;
                _selectedIds.add(m.id);
              });
            }
          : null,
      padding: const EdgeInsets.all(13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_selectionMode)
            Checkbox(
              value: selected,
              onChanged: (v) {
                setState(() {
                  if (v == true) {
                    _selectedIds.add(m.id);
                  } else {
                    _selectedIds.remove(m.id);
                  }
                });
              },
            ),
          if (!compact || !_selectionMode) ...[
            IosSquircleIcon(
              icon: MeterUiHelper.resourceIcon(resCode),
              color: resColor,
              size: 36,
              soft: true,
            ),
            const SizedBox(width: 11),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${MeterUiHelper.resourceShortLabel(resCode)} · № ${m.serialNumber} (${m.brand} ${m.model})',
                        maxLines: compact ? null : 1,
                        overflow: compact ? TextOverflow.visible : TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (!m.isActive)
                      const IosStatusPill(
                        label: 'Архив',
                        color: Colors.blueGrey,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (m.locationName != null) m.locationName!,
                    if (acc?.apartment != null) 'кв. ${acc!.apartment}',
                    if (acc?.accountNumber != null) 'Л/С ${acc!.accountNumber}',
                    if (acc?.fio != null) acc!.fio!,
                  ].join(' · '),
                  maxLines: compact ? null : 1,
                  overflow: compact ? TextOverflow.visible : TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFFD1D1D6)
                        : const Color(0xFF44444C),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  readingSummary,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    MeterVerificationBadge(
                      status: m.verificationStatus,
                      daysLeft: m.daysUntilVerification,
                      nextVerificationDate: m.nextVerificationDate,
                      compact: true,
                    ),
                    MeterGisBadge(
                      hasGisNumber: m.hasGisNumber,
                      gisSyncStatus: m.gisSyncStatus,
                      gisArchivePending: m.gisArchivePending,
                      compact: true,
                    ),
                  ],
                ),
                if (compact && quickReading != null) quickReading,
              ],
            ),
          ),
          if (!compact && quickReading != null) quickReading,
        ],
      ),
    );
  }
}
