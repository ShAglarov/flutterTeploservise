// Экран «Фиксация работ и услуг» дома.
//
// Открывается из карточки дома (house_form_dialog). Показывает
// фактические данные работ за конкретный месяц/год:
// плановые цены/объёмы (предзаполнены) + фактические (вводит пользователь).
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/base_api_service.dart';
import '../services/realtime_event_bus.dart';
import '../utils/app_theme.dart';
import '../utils/gis_work_values.dart';
import '../utils/realtime_screen_mixin.dart';
import 'ios_ui.dart';
import 'live_conflict_guard.dart';

/// Данные одной работы фиксации.
class _ReportItem {
  final String workUuid;
  final String code;
  final String title;
  String? planPrice;
  String? factPrice;
  String? planVolume;
  String? factVolume;
  String? planQuantity;
  String? factQuantity;
  String? planTotalCost;
  String? factTotalCost;

  _ReportItem({
    required this.workUuid,
    required this.code,
    required this.title,
    this.planPrice,
    this.factPrice,
    this.planVolume,
    this.factVolume,
    this.planQuantity,
    this.factQuantity,
    this.planTotalCost,
    this.factTotalCost,
  });

  factory _ReportItem.fromJson(Map<String, dynamic> j) => _ReportItem(
        workUuid: j['work_uuid'] ?? '',
        code: j['code'] ?? j['work_code'] ?? '',
        title: j['title'] ?? '',
        planPrice: j['plan_price']?.toString(),
        factPrice: j['fact_price']?.toString(),
        planVolume: j['plan_volume']?.toString(),
        factVolume: j['fact_volume']?.toString(),
        planQuantity: j['plan_quantity']?.toString(),
        factQuantity: j['fact_quantity']?.toString(),
        planTotalCost: j['plan_total_cost']?.toString(),
        factTotalCost: j['fact_total_cost']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'work_uuid': workUuid,
        'plan_price': planPrice,
        'fact_price': factPrice,
        'plan_volume': planVolume,
        'fact_volume': factVolume,
        'plan_quantity': planQuantity,
        'fact_quantity': factQuantity,
        'plan_total_cost': planTotalCost,
        'fact_total_cost': factTotalCost,
      };

  bool get hasData => gisWorkReady(
        price: factPrice,
        volume: factVolume,
        quantity: factQuantity,
        total: factTotalCost,
        report: true,
      );

  bool get hasFactConflict =>
      factTotalCost != null &&
      factTotalCost!.isNotEmpty &&
      ((factPrice != null && factPrice!.isNotEmpty) ||
          (factVolume != null && factVolume!.isNotEmpty));
}

/// Узел каталога работ.
class _CatalogNode {
  final String code;
  final String title;
  final String uuid;
  final bool isParent;
  final int depth;
  final List<_CatalogNode> children;

  _CatalogNode({
    required this.code,
    required this.title,
    required this.uuid,
    required this.isParent,
    required this.depth,
    List<_CatalogNode>? children,
  }) : children = children ?? [];
}

class HouseWorkReportsScreen extends ConsumerStatefulWidget {
  final int locationId;
  final String houseName;

  const HouseWorkReportsScreen({
    super.key,
    required this.locationId,
    required this.houseName,
  });

  @override
  ConsumerState<HouseWorkReportsScreen> createState() =>
      _HouseWorkReportsScreenState();
}

class _HouseWorkReportsScreenState
    extends ConsumerState<HouseWorkReportsScreen>
    with RealtimeScreenMixin<HouseWorkReportsScreen> {
  List<_ReportItem> _items = [];
  Map<String, dynamic>? _templatePlan;
  List<_CatalogNode> _catalogRoots = [];
  Map<String, _CatalogNode> _catalogFlat = {};
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  int _request = 0;
  bool _autoFilling = false;
  String? _error;
  late int _year;
  late int _month;
  late final LiveConflictController _conflictCtrl;

  static const _monthNames = [
    '', 'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
    'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
  ];

  static const _monthShortNames = [
    '', 'Янв', 'Фев', 'Мар', 'Апр', 'Май', 'Июн',
    'Июл', 'Авг', 'Сен', 'Окт', 'Ноя', 'Дек',
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = now.month;
    _conflictCtrl = LiveConflictController(
      entityType: 'work_report',
      entityId: widget.locationId,
      onAcceptServerData: (data) {
        final rawItems = data['items'];
        final dataYear = data['year'];
        final dataMonth = data['month'];
        if (rawItems is List &&
            (dataYear == null || dataYear == _year) &&
            (dataMonth == null || dataMonth == _month) &&
            mounted) {
          setState(() {
            _items = rawItems
                .map((e) => _ReportItem.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList();
            _dirty = false;
          });
        } else {
          setState(() => _dirty = false);
          _load(silent: true);
        }
      },
    );
    _conflictCtrl.addListener(_onConflictChanged);
    _load();
    subscribeRealtime(
      {'house_work', 'work_plan', 'work_report'},
      readsFromServer: true,
      onEvents: (_) => _load(silent: true),
      where: (e) {
        if (e.isSystemReload) return true;
        final owner = e.locationId ?? e.changes?['location_id'] ??
            (e.parentType == 'saved_location' ? e.parentId : null);
        if (owner != null && owner.toString() != widget.locationId.toString()) return false;
        final year = e.entityData?['year'] ?? e.changes?['year'];
        if (year != null && year.toString() != _year.toString()) return false;
        final month = e.entityData?['month'] ?? e.changes?['month'];
        if (month != null && month.toString() != _month.toString()) return false;
        return true;
      },
    );
  }

  void _onConflictChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _conflictCtrl.removeListener(_onConflictChanged);
    _conflictCtrl.dispose();
    super.dispose();
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    return showIosConfirmDialog(
      context,
      title: 'Выйти без сохранения?',
      message: 'Несохранённые изменения фиксации работ будут потеряны.',
      cancelLabel: 'Продолжить',
      confirmLabel: 'Выйти',
      isDestructive: true,
      barrierDismissible: false,
      icon: Icons.warning_amber_rounded,
    );
  }

  Future<void> _load({bool silent = false}) async {
    final request = ++_request;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final dio = ref.read(dioProvider);
      final responses = await Future.wait([
        dio.get('/work-reports/${widget.locationId}',
            queryParameters: {'year': _year, 'month': _month}),
        dio.get('/house-works/catalog'),
      ]);
      if (!mounted || request != _request) return;
      final reportData = responses[0].data as Map<String, dynamic>;
      final catalogData = responses[1].data as Map<String, dynamic>;

      final items = (reportData['items'] as List)
          .map((e) => _ReportItem.fromJson(e as Map<String, dynamic>))
          .toList();

      final catalogItems =
          (catalogData['items'] as List).cast<Map<String, dynamic>>();

      _templatePlan = (reportData['template_plan'] as Map?)?.cast<String, dynamic>();
      _buildTree(_templatePlan == null
          ? catalogItems
          : catalogItems.where((row) => _templatePlan!.containsKey(row['u'])).toList());

      if (_dirty) {
        final version = reportData['updated_at']?.toString();
        if (version == null || version != _conflictCtrl.baseVersion) {
          _conflictCtrl.markDirty('items');
          _conflictCtrl.handleRemoteEvent(RealtimeDomainEvent.fromActionMap({
            'entity_type': 'work_report',
            'entity_id': widget.locationId,
            'action_type': 'update',
            'entity_data': reportData,
          }));
        }
        setState(() => _loading = false);
        return;
      }
      _conflictCtrl.resetDirty(
        newBaseVersion: reportData['updated_at']?.toString(),
      );
      setState(() {
        _items = items;
        _error = null;
        _dirty = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        if (!silent || _items.isEmpty) _error = _errorText(e);
      });
    }
  }

  void _buildTree(List<Map<String, dynamic>> items) {
    final flat = <String, _CatalogNode>{};
    final roots = <_CatalogNode>[];

    for (final item in items) {
      final code = item['c'] as String;
      final title = item['t'] as String;
      final uuid = item['u'] as String;
      final isParent = item['p'] == true;

      final depth = '.'.allMatches(code).length;

      final node = _CatalogNode(
        code: code,
        title: title,
        uuid: uuid,
        isParent: isParent,
        depth: depth,
      );
      flat[code] = node;

      final parts = code.split('.').where((s) => s.isNotEmpty).toList();
      if (parts.length > 1) {
        final parentCode = '${parts.sublist(0, parts.length - 1).join('.')}.';
        final parent = flat[parentCode];
        if (parent != null) {
          parent.children.add(node);
          continue;
        }
      }
      roots.add(node);
    }
    _catalogRoots = roots;
    _catalogFlat = flat;
  }

  Set<String> get _selectedUuids => _items.map((w) => w.workUuid).toSet();

  void _toggleWork(String uuid, String code, String title) {
    final selected = _selectedUuids;
    setState(() {
      if (selected.contains(uuid)) {
        _items.removeWhere((w) => w.workUuid == uuid);
      } else {
        _items.add(_ReportItem.fromJson({
          'work_uuid': uuid,
          'code': code,
          'title': title,
          ...?(_templatePlan?[uuid] as Map?)?.cast<String, dynamic>(),
        }));
      }
      _dirty = true;
    });
  }

  Future<void> _save() async {
    if (_conflictCtrl.hasWarning) return;
    for (final item in _items) {
      if (_templatePlan != null && !_templatePlan!.containsKey(item.workUuid)) {
        _toast('Работы ${item.code} нет в плане ГИС ЖКХ за выбранный период',
            AppTheme.red(context));
        return;
      }
      if (!item.hasData) {
        _toast(
          'Работа ${item.code} — укажите цену, объём и количество либо итоговую стоимость. Все значения должны быть больше нуля.',
          AppTheme.red(context),
        );
        return;
      }
    }
    ++_request;
    setState(() => _saving = true);
    try {
      final dio = ref.read(dioProvider);
      final body = {
        'year': _year,
        'month': _month,
        'items': _items.map((w) => w.toJson()).toList(),
      };
      final headers = _conflictCtrl.buildConcurrencyHeaders();
      final resp = await dio.put(
        '/work-reports/${widget.locationId}',
        data: body,
        options: headers.isNotEmpty ? Options(headers: headers) : null,
      );
      final saved = (resp.data['items'] as List)
          .map((e) => _ReportItem.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      _conflictCtrl.resetDirty(
        newBaseVersion: resp.data is Map ? resp.data['updated_at']?.toString() : null,
      );
      setState(() {
        _items = saved;
        _saving = false;
        _dirty = false;
      });
      _toast('Фиксация сохранена', AppTheme.green(context));
    } catch (e) {
      if (_dirty) _conflictCtrl.markDirty('items');
      if (_conflictCtrl.handleHttpConflict(e)) {
        if (mounted) setState(() => _saving = false);
        return;
      }
      if (!mounted) return;
      setState(() => _saving = false);
      _toast(_errorText(e), AppTheme.red(context));
    }
  }

  Future<void> _autoFill() async {
    setState(() => _autoFilling = true);
    try {
      final dio = ref.read(dioProvider);
      final resp = await dio.post(
        '/work-reports/${widget.locationId}/auto-fill',
        data: {'year': _year, 'month': _month},
      );
      final data = resp.data as Map<String, dynamic>;
      final proposed = (data['items'] as List)
          .map((e) => _ReportItem.fromJson(e as Map<String, dynamic>))
          .toList();

      if (!mounted) return;

      final accept = await showDialog<bool>(
        context: context,
        builder: (ctx) => _ReportAutoFillDialog(
          periodLabel: '${_monthNames[_month]} $_year',
          proposedCount: proposed.length,
        ),
      );

      if (accept == true && mounted) {
        setState(() {
          _items = proposed;
          _dirty = true;
        });
        _toast('Заполнено ${proposed.length} работ', AppTheme.green(context));
      }
    } catch (e) {
      if (mounted) _toast(_errorText(e), AppTheme.red(context));
    } finally {
      if (mounted) setState(() => _autoFilling = false);
    }
  }

  Future<void> _changeMonth(int delta) async {
    if (_saving || _autoFilling || !await _confirmLeave() || !mounted) return;
    int newMonth = _month + delta;
    int newYear = _year;
    if (newMonth < 1) {
      newMonth = 12;
      newYear--;
    } else if (newMonth > 12) {
      newMonth = 1;
      newYear++;
    }
    setState(() {
      _month = newMonth;
      _year = newYear;
      _dirty = false;
    });
    _load();
  }

  // ─────────────── UI ───────────────

  Color _secondaryTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFD1D1D6) : const Color(0xFF3A3A44);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final secondary = _secondaryTextColor(context);
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 480;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final canPop = ModalRoute.of(context)?.impliesAppBarDismissal ?? false;
    final compactSubHeight = (12.5 * textScale * 1.25 + 10).ceilToDouble();
    final filledCount = _items.where((w) =>
        w.hasData && (_templatePlan == null || _templatePlan!.containsKey(w.workUuid))).length;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        final navigator = Navigator.of(context);
        if (await _confirmLeave()) {
          navigator.pop();
        }
      },
      child: Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        centerTitle: compact ? false : null,
        titleSpacing: compact ? (canPop ? 0 : 12) : null,
        toolbarHeight: compact && textScale > 1.2
            ? (17 * textScale * 1.15 * 2 + 10).clamp(56.0, 96.0)
            : null,
        title: compact
            ? const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Text(
                  'Фиксация работ',
                  maxLines: 2,
                  softWrap: true,
                  style: TextStyle(fontSize: 17, height: 1.15),
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Фиксация работ'),
                  const SizedBox(height: 1),
                  Text(
                    widget.houseName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: secondary,
                    ),
                  ),
                ],
              ),
        actions: [
          IosCircleIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Обновить',
            onPressed: (_loading || _saving) ? null : _load,
          ),
          const SizedBox(width: 6),
          if (_autoFilling)
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.subtleFill(context),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IosCircleIconButton(
              icon: Icons.auto_fix_high_rounded,
              tooltip: 'Автозаполнение',
              onPressed: (_loading || _saving) ? null : _autoFill,
            ),
          const SizedBox(width: 6),
          IosCircleIconButton(
            icon: Icons.add_rounded,
            tooltip: 'Добавить работу',
            onPressed: (_loading || _saving) ? null : _showCatalogPicker,
          ),
          const SizedBox(width: 12),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(
            compact ? compactSubHeight + 0.75 : 0.75,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Text(
                    widget.houseName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                      color: secondary,
                    ),
                  ),
                ),
              Container(
                height: 0.75,
                color: AppTheme.glassBorder(context),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          _periodSelector(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: LiveConflictBanner(
              controller: _conflictCtrl,
              entityLabel: 'Фиксация работ',
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
      bottomNavigationBar: _items.isNotEmpty
          ? Container(
              decoration: BoxDecoration(
                color: cs.surface,
                border: Border(
                  top: BorderSide(
                    color: AppTheme.glassBorder(context),
                    width: 0.75,
                  ),
                ),
              ),
              child: SafeArea(
                child: Center(
                  heightFactor: 1,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 1040),
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              IosStatusPill(
                                label: '${_items.length} работ',
                                color: AppTheme.systemMint,
                              ),
                              IosStatusPill(
                                label: '$filledCount заполнены',
                                color: filledCount == _items.length
                                    ? AppTheme.green(context)
                                    : AppTheme.accent(context),
                              ),
                              if (_dirty)
                                IosStatusPill(
                                  label: 'Не сохранено',
                                  color: AppTheme.orange(context),
                                  showDot: true,
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        _saving
                            ? const SizedBox(
                                width: 44,
                                height: 44,
                                child: Center(
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                ),
                              )
                            : FilledButton.icon(
                                onPressed:
                                    (_dirty && !_conflictCtrl.hasWarning) ? _save : null,
                                icon: const Icon(Icons.save_rounded, size: 18),
                                label: const Text('Сохранить'),
                              ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : null,
      ),
    );
  }

  Widget _periodSelector() {
    final cs = Theme.of(context).colorScheme;
    final secondary = _secondaryTextColor(context);
    final width = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final compact = width < 420;
    final stackCountPill = compact && textScale > 1.15;
    final hPad = AppTheme.pageHorizontalPadding(width);

    return IosAdaptiveBody(
      maxWidth: 1040,
      addDesktopPadding: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 4),
        child: IosGlassCard(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: 8,
          ),
          child: Row(
            children: [
              IosCircleIconButton(
                icon: Icons.chevron_left_rounded,
                tooltip: 'Предыдущий месяц',
                onPressed: _loading ? null : () => _changeMonth(-1),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Center(
                  child: InkWell(
                    onTap: _loading ? null : _pickMonthYear,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 6 : 12,
                        vertical: 6,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.calendar_month_rounded,
                                size: 18,
                                color: AppTheme.systemMint,
                              ),
                              SizedBox(width: compact ? 6 : 8),
                              Flexible(
                                child: Text(
                                  '${_monthNames[_month]} $_year',
                                  textAlign: TextAlign.center,
                                  softWrap: true,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurface,
                                    letterSpacing: -0.2,
                                    height: 1.15,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.unfold_more_rounded,
                                size: 17,
                                color: secondary,
                              ),
                              if (!_loading &&
                                  _error == null &&
                                  !stackCountPill) ...[
                                const SizedBox(width: 8),
                                IosStatusPill(
                                  label: '${_items.length}',
                                  color: AppTheme.systemMint,
                                ),
                              ],
                            ],
                          ),
                          if (!_loading &&
                              _error == null &&
                              stackCountPill) ...[
                            const SizedBox(height: 4),
                            IosStatusPill(
                              label: '${_items.length}',
                              color: AppTheme.systemMint,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IosCircleIconButton(
                icon: Icons.chevron_right_rounded,
                tooltip: 'Следующий месяц',
                onPressed: _loading ? null : () => _changeMonth(1),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickMonthYear() async {
    final result = await showDialog<Map<String, int>>(
      context: context,
      builder: (ctx) => _PeriodPickerDialog(
        initialYear: _year,
        initialMonth: _month,
        monthShortNames: _monthShortNames,
      ),
    );
    if (result != null && mounted && !_saving && !_autoFilling &&
        await _confirmLeave() && mounted) {
      setState(() {
        _year = result['year']!;
        _month = result['month']!;
        _dirty = false;
      });
      _load();
    }
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _errorState();
    }
    if (_items.isEmpty) {
      return IosEmptyState(
        icon: Icons.assignment_outlined,
        iconColor: AppTheme.systemMint,
        title: 'Нет данных фиксации',
        subtitle: 'За ${_monthNames[_month]} $_year работы не заполнены',
        action: Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _autoFilling ? null : _autoFill,
              icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
              label: const Text('Автозаполнение'),
            ),
            FilledButton.icon(
              onPressed: _showCatalogPicker,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Добавить работу'),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final hPad = AppTheme.pageHorizontalPadding(constraints.maxWidth);
          return IosAdaptiveBody(
            maxWidth: 1040,
            addDesktopPadding: false,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 88),
              itemCount: _items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _buildItemCard(i),
            ),
          );
        },
      ),
    );
  }

  Widget _errorState() {
    final cs = Theme.of(context).colorScheme;
    final secondary = _secondaryTextColor(context);
    final red = AppTheme.red(context);

    return LayoutBuilder(
      builder: (ctx, box) {
        final compact = box.maxHeight < 280;
        final inlineAction = compact && box.maxWidth >= 460;
        final hPad = AppTheme.pageHorizontalPadding(box.maxWidth);
        final retryBtn = FilledButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Повторить'),
        );

        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? hPad : 24,
            vertical: compact ? 6 : 20,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (box.maxHeight - (compact ? 12 : 40))
                  .clamp(0.0, double.infinity),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: compact ? 640 : 460),
                child: compact
                    ? IosGlassCard(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                IosSquircleIcon(
                                  icon: Icons.error_outline_rounded,
                                  color: red,
                                  size: 36,
                                  iconSize: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Ошибка загрузки',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                ),
                                if (inlineAction) ...[
                                  const SizedBox(width: 10),
                                  retryBtn,
                                ],
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _error!,
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.35,
                                color: secondary,
                              ),
                            ),
                            if (!inlineAction) ...[
                              const SizedBox(height: 12),
                              retryBtn,
                            ],
                          ],
                        ),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IosSquircleIcon(
                            icon: Icons.error_outline_rounded,
                            color: red,
                            size: 56,
                            iconSize: 28,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Ошибка загрузки',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.45,
                              color: secondary,
                            ),
                          ),
                          const SizedBox(height: 20),
                          retryBtn,
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildItemCard(int index) {
    final cs = Theme.of(context).colorScheme;
    final orange = AppTheme.orange(context);
    final item = _items[index];
    final inPlan = _templatePlan == null || _templatePlan!.containsKey(item.workUuid);

    return KeyedSubtree(
      key: ObjectKey(item),
      child: IosGlassCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: status + code/title + delete
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    inPlan && item.hasData
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 21,
                    color: inPlan && item.hasData
                        ? AppTheme.green(context)
                        : cs.onSurface.withAlpha(80),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.code.isNotEmpty)
                        Text(
                          item.code,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.accent(context),
                          ),
                        ),
                      Text(
                        item.title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: cs.onSurface,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IosCircleIconButton(
                  icon: Icons.delete_outline_rounded,
                  tooltip: 'Удалить',
                  iconColor: AppTheme.red(context),
                  size: 30,
                  iconSize: 16,
                  onPressed: () {
                    setState(() {
                      _items.removeAt(index);
                      _dirty = true;
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Плановые данные (readonly) в стеклянной плитке
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.subtleFill(context),
                borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
                border: Border.all(
                  color: AppTheme.glassBorder(context),
                  width: 0.75,
                ),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 560;
                  final planCells = [
                    _planMetric('Расч. цена', item.planPrice),
                    _planMetric('Объём план', item.planVolume),
                    _planMetric('Кол-во план', item.planQuantity),
                    _planMetric('Итого расч.', item.planTotalCost),
                  ];
                  if (wide) {
                    return Row(
                      children: [
                        for (int i = 0; i < planCells.length; i++) ...[
                          if (i > 0) const SizedBox(width: 12),
                          Expanded(child: planCells[i]),
                        ],
                      ],
                    );
                  }
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: planCells[0]),
                          const SizedBox(width: 12),
                          Expanded(child: planCells[1]),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: planCells[2]),
                          const SizedBox(width: 12),
                          Expanded(child: planCells[3]),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Divider(
              height: 0.75,
              thickness: 0.75,
              color: AppTheme.glassBorder(context),
            ),
            const SizedBox(height: 12),
            // Фактические данные (editable)
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 620;
                final factFields = [
                  _factField('Факт. цена', item.factPrice, GisWorkNumber.price, (v) {
                    setState(() {
                      item.factPrice = v;
                      _dirty = true;
                    });
                  }),
                  _factField('Объём факт', item.factVolume, GisWorkNumber.volume, (v) {
                    setState(() {
                      item.factVolume = v;
                      _dirty = true;
                    });
                  }),
                  _factField(
                    'Кол-во факт',
                    item.factQuantity,
                    GisWorkNumber.factQuantity,
                    (v) {
                      setState(() {
                        item.factQuantity = v;
                        _dirty = true;
                      });
                    },
                  ),
                  _factField('Итого факт.', item.factTotalCost, GisWorkNumber.total, (v) {
                    setState(() {
                      item.factTotalCost = v;
                      _dirty = true;
                    });
                  }),
                ];
                if (wide) {
                  return Row(
                    children: [
                      for (int i = 0; i < factFields.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: factFields[i]),
                      ],
                    ],
                  );
                }
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: factFields[0]),
                        const SizedBox(width: 8),
                        Expanded(child: factFields[1]),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: factFields[2]),
                        const SizedBox(width: 8),
                        Expanded(child: factFields[3]),
                      ],
                    ),
                  ],
                );
              },
            ),
            if (!inPlan)
              Text('Этой работы нет в плане ГИС ЖКХ за выбранный период.',
                  style: TextStyle(fontSize: 12, color: orange)),
            if (!item.hasData && !item.hasFactConflict)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Укажите цену, объём и количество либо итоговую стоимость. Все значения должны быть больше нуля.',
                  style: TextStyle(fontSize: 12, color: orange),
                ),
              ),
            if (item.hasFactConflict) ...[
              const SizedBox(height: 10),
              IosGlassCard(
                borderRadius: AppTheme.fieldCornerRadius,
                tintColor: orange,
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 15, color: orange),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Если заполнено «Итого факт.», «Факт. цена» и '
                        '«Объём факт» должны быть пустыми',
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
          ],
        ),
      ),
    );
  }

  Widget _planMetric(String label, String? value) {
    final cs = Theme.of(context).colorScheme;
    final hasValue = value != null && value.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: cs.onSurface.withAlpha(130),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          hasValue ? value : '—',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: hasValue ? FontWeight.w600 : FontWeight.w400,
            color: hasValue ? cs.onSurface : cs.onSurface.withAlpha(90),
          ),
        ),
      ],
    );
  }

  Widget _factField(
    String label,
    String? value,
    GisWorkNumber number,
    void Function(String) onChanged,
  ) {
    return TextFormField(
      initialValue: value ?? '',
      onChanged: onChanged,
      keyboardType: TextInputType.numberWithOptions(decimal: number.fraction > 0),
      inputFormatters: [number.formatter],
      style: const TextStyle(fontSize: 13.5),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 12),
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.fieldCornerRadius),
        ),
      ),
    );
  }

  // ─────────────── Catalog picker ───────────────

  void _showCatalogPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTheme.sheetCornerRadius),
        ),
      ),
      builder: (_) => _CatalogPickerSheet(
        roots: _catalogRoots,
        flat: _catalogFlat,
        selected: _selectedUuids,
        onToggle: _toggleWork,
      ),
    );
  }

  // ─────────────── helpers ───────────────

  void _toast(String msg, Color color) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
  }

  String _errorText(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data.containsKey('detail')) {
        return data['detail'].toString();
      }
      return e.message ?? e.toString();
    }
    return e.toString();
  }
}

// ─────────────── Auto-fill dialog ───────────────

class _ReportAutoFillDialog extends StatelessWidget {
  final String periodLabel;
  final int proposedCount;

  const _ReportAutoFillDialog({
    required this.periodLabel,
    required this.proposedCount,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IosDialogShell(
      maxWidth: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IosSheetHeader(
            showHandle: false,
            title: 'Автозаполнение фиксации',
            subtitle: periodLabel,
            icon: Icons.auto_fix_high_rounded,
            iconColor: AppTheme.systemMint,
            onClose: () => Navigator.pop(context, false),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$proposedCount работ за $periodLabel',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Заменить текущие строки и скопировать плановые значения в фактические? '
                  'Проверьте выполненные работы и суммы перед сохранением.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: cs.onSurface.withAlpha(155),
                  ),
                ),
              ],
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
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Отмена'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Скопировать'),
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

// ─────────────── Period picker dialog ───────────────

class _PeriodPickerDialog extends StatefulWidget {
  final int initialYear;
  final int initialMonth;
  final List<String> monthShortNames;

  const _PeriodPickerDialog({
    required this.initialYear,
    required this.initialMonth,
    required this.monthShortNames,
  });

  @override
  State<_PeriodPickerDialog> createState() => _PeriodPickerDialogState();
}

class _PeriodPickerDialogState extends State<_PeriodPickerDialog> {
  late int _selYear;
  late int _selMonth;
  bool _pickingYear = false;

  @override
  void initState() {
    super.initState();
    _selYear = widget.initialYear;
    _selMonth = widget.initialMonth;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = AppTheme.accent(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondary =
        isDark ? const Color(0xFFD1D1D6) : const Color(0xFF3A3A44);
    final screenSize = MediaQuery.sizeOf(context);
    final isShort = screenSize.height < 420;
    final isNarrow = screenSize.width < 380;
    final hPad = isNarrow ? 12.0 : 16.0;
    final vPad = isShort ? 4.0 : 14.0;
    final firstYear = _selYear < 2000 ? _selYear : 2000;
    final lastYear = _selYear > 2100 ? _selYear : 2100;

    return IosDialogShell(
      maxWidth: 420,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 16,
        vertical: isShort ? 6 : 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IosSheetHeader(
            showHandle: false,
            title: 'Выбор периода',
            titleMaxLines: 2,
            icon: Icons.calendar_month_rounded,
            iconColor: accent,
            onClose: () => Navigator.pop(context),
          ),
          Flexible(
            child: LayoutBuilder(
              builder: (ctx, box) {
                final yearBar = IosGlassCard(
                  borderRadius: AppTheme.fieldCornerRadius,
                  padding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: isShort ? 2 : 6,
                  ),
                  child: Row(
                    children: [
                      IosCircleIconButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'Предыдущий год',
                        onPressed: () => setState(() => _selYear--),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Center(
                          child: Tooltip(
                            message: _pickingYear
                                ? 'Вернуться к выбору месяца'
                                : 'Выбрать год',
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: () => setState(
                                  () => _pickingYear = !_pickingYear,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: isShort ? 4 : 6,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          '$_selYear год',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: -0.25,
                                            color: _pickingYear
                                                ? accent
                                                : cs.onSurface,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        _pickingYear
                                            ? Icons.expand_less_rounded
                                            : Icons.unfold_more_rounded,
                                        size: 18,
                                        color: _pickingYear
                                            ? accent
                                            : secondary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IosCircleIconButton(
                        icon: Icons.chevron_right_rounded,
                        tooltip: 'Следующий год',
                        onPressed: () => setState(() => _selYear++),
                      ),
                    ],
                  ),
                );

                Widget buildYearGrid(double viewportHeight) {
                  return SizedBox(
                    height: viewportHeight,
                    child: _PeriodYearGrid(
                      key: ValueKey(
                        'period_year_grid_${firstYear}_$lastYear',
                      ),
                      firstYear: firstYear,
                      lastYear: lastYear,
                      selectedYear: _selYear,
                      viewportHeight: viewportHeight,
                      accent: accent,
                      isDark: isDark,
                      onSurface: cs.onSurface,
                      onSelected: (year) => setState(() {
                        _selYear = year;
                        _pickingYear = false;
                      }),
                    ),
                  );
                }

                if (_pickingYear && box.maxHeight >= 150) {
                  return Padding(
                    padding: EdgeInsets.fromLTRB(hPad, vPad, hPad, vPad),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        yearBar,
                        SizedBox(height: isShort ? 4 : 12),
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 240),
                            child: LayoutBuilder(
                              builder: (_, gridBox) => buildYearGrid(
                                gridBox.maxHeight.isFinite
                                    ? gridBox.maxHeight
                                    : 240.0,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(hPad, vPad, hPad, vPad),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      yearBar,
                      SizedBox(height: isShort ? 4 : 14),
                      if (_pickingYear)
                        buildYearGrid(112.0)
                      else
                        for (int row = 0; row < 3; row++) ...[
                          if (row > 0) SizedBox(height: isShort ? 5 : 8),
                          Row(
                            children: [
                              for (int col = 0; col < 4; col++) ...[
                                if (col > 0)
                                  SizedBox(width: isNarrow ? 6 : 8),
                                Expanded(
                                  child: _monthTile(
                                    month: row * 4 + col + 1,
                                    accent: accent,
                                    isDark: isDark,
                                    onSurface: cs.onSurface,
                                    compact: isShort,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                    ],
                  ),
                );
              },
            ),
          ),
          Divider(
            height: 0.75,
            thickness: 0.75,
            color: AppTheme.glassBorder(context),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              hPad,
              isShort ? 6 : 12,
              hPad,
              isShort ? 6 : 14,
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: isShort ? 6 : 10,
                      ),
                      minimumSize: Size(0, isShort ? 36 : 42),
                      tapTargetSize: isShort
                          ? MaterialTapTargetSize.shrinkWrap
                          : null,
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Отмена'),
                  ),
                ),
                SizedBox(width: isNarrow ? 8 : 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: isShort ? 6 : 10,
                      ),
                      minimumSize: Size(0, isShort ? 36 : 42),
                      tapTargetSize: isShort
                          ? MaterialTapTargetSize.shrinkWrap
                          : null,
                    ),
                    onPressed: () => Navigator.pop(
                      context,
                      {'year': _selYear, 'month': _selMonth},
                    ),
                    child: const Text('Выбрать'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _monthTile({
    required int month,
    required Color accent,
    required bool isDark,
    required Color onSurface,
    bool compact = false,
  }) {
    final selected = month == _selMonth;
    return Material(
      color: selected
          ? accent.withAlpha(isDark ? 55 : 32)
          : AppTheme.subtleFill(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => setState(() => _selMonth = month),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: BoxConstraints(minHeight: compact ? 32 : 40),
          padding: EdgeInsets.symmetric(
            horizontal: 4,
            vertical: compact ? 3 : 6,
          ),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? accent : AppTheme.glassBorder(context),
              width: selected ? 1.2 : 0.75,
            ),
          ),
          child: Text(
            widget.monthShortNames[month],
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? accent : onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _PeriodYearGrid extends StatefulWidget {
  final int firstYear;
  final int lastYear;
  final int selectedYear;
  final double viewportHeight;
  final Color accent;
  final bool isDark;
  final Color onSurface;
  final ValueChanged<int> onSelected;

  const _PeriodYearGrid({
    super.key,
    required this.firstYear,
    required this.lastYear,
    required this.selectedYear,
    required this.viewportHeight,
    required this.accent,
    required this.isDark,
    required this.onSurface,
    required this.onSelected,
  });

  @override
  State<_PeriodYearGrid> createState() => _PeriodYearGridState();
}

class _PeriodYearGridState extends State<_PeriodYearGrid> {
  static const int _cols = 3;
  static const double _rowSpacing = 6.0;
  static const double _vPad = 4.0;

  ScrollController? _controller;
  double _lastTextScale = 1.0;

  double _rowHeightFor(double textScale) =>
      (15.0 * textScale * 1.2 + 16.0).clamp(40.0, 72.0);

  double _offsetFor(int year, double viewportHeight, double textScale) {
    final total = widget.lastYear - widget.firstYear + 1;
    if (total <= 0) return 0.0;
    final rowHeight = _rowHeightFor(textScale);
    final stride = rowHeight + _rowSpacing;
    final totalRows = (total + _cols - 1) ~/ _cols;
    final contentHeight =
        totalRows * rowHeight + (totalRows - 1) * _rowSpacing + _vPad * 2;
    final maxExtent = (contentHeight - viewportHeight).clamp(0.0, double.infinity);
    final idx = (year - widget.firstYear).clamp(0, total - 1);
    final row = idx ~/ _cols;
    final rowCenter = _vPad + row * stride + rowHeight / 2;
    return (rowCenter - viewportHeight / 2).clamp(0.0, maxExtent);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    _lastTextScale = textScale;
    _controller ??= ScrollController(
      initialScrollOffset: _offsetFor(
        widget.selectedYear,
        widget.viewportHeight,
        textScale,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _PeriodYearGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller != null &&
        _controller!.hasClients &&
        (widget.selectedYear != oldWidget.selectedYear ||
            widget.viewportHeight != oldWidget.viewportHeight ||
            widget.firstYear != oldWidget.firstYear ||
            widget.lastYear != oldWidget.lastYear)) {
      _controller!.jumpTo(
        _offsetFor(widget.selectedYear, widget.viewportHeight, _lastTextScale),
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final rowHeight = _rowHeightFor(textScale);
    final count = widget.lastYear - widget.firstYear + 1;
    final currentYear = DateTime.now().year;

    return GridView.builder(
      controller: _controller,
      padding: const EdgeInsets.symmetric(vertical: _vPad),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _cols,
        mainAxisExtent: rowHeight,
        mainAxisSpacing: _rowSpacing,
        crossAxisSpacing: 8,
      ),
      itemCount: count,
      itemBuilder: (ctx, index) {
        final year = widget.firstYear + index;
        final selected = year == widget.selectedYear;
        final isCurrent = year == currentYear;

        return Semantics(
          selected: selected,
          button: true,
          child: Material(
            color: selected
                ? widget.accent
                : AppTheme.subtleFill(ctx),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: () => widget.onSelected(year),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected || isCurrent
                        ? widget.accent
                        : AppTheme.glassBorder(ctx),
                    width: selected || isCurrent ? 1.2 : 0.75,
                  ),
                ),
                child: Text(
                  '$year',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: selected || isCurrent
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: selected
                        ? Colors.white
                        : isCurrent
                            ? widget.accent
                            : widget.onSurface,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ─────────────── Catalog picker bottom sheet ───────────────

class _CatalogPickerSheet extends StatefulWidget {
  final List<_CatalogNode> roots;
  final Map<String, _CatalogNode> flat;
  final Set<String> selected;
  final void Function(String uuid, String code, String title) onToggle;

  const _CatalogPickerSheet({
    required this.roots,
    required this.flat,
    required this.selected,
    required this.onToggle,
  });

  @override
  State<_CatalogPickerSheet> createState() => _CatalogPickerSheetState();
}

class _CatalogPickerSheetState extends State<_CatalogPickerSheet> {
  String _query = '';
  final _queryCtrl = TextEditingController();
  final _expanded = <String>{};
  late Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set<String>.from(widget.selected);
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  List<_CatalogNode> get _filtered {
    if (_query.isEmpty) return widget.roots;
    final q = _query.toLowerCase();
    return _filterNodes(widget.roots, q);
  }

  List<_CatalogNode> _filterNodes(List<_CatalogNode> nodes, String q) {
    final result = <_CatalogNode>[];
    for (final n in nodes) {
      final matches = n.code.toLowerCase().contains(q) ||
          n.title.toLowerCase().contains(q);
      final childMatches = _filterNodes(n.children, q);
      if (matches || childMatches.isNotEmpty) {
        result.add(_CatalogNode(
          code: n.code,
          title: n.title,
          uuid: n.uuid,
          isParent: n.isParent,
          depth: n.depth,
          children: childMatches.isNotEmpty ? childMatches : n.children,
        ));
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondary =
        isDark ? const Color(0xFFD1D1D6) : const Color(0xFF3A3A44);
    final hintColor =
        isDark ? const Color(0xFFC2C2CA) : const Color(0xFF484852);
    final screenSize = MediaQuery.sizeOf(context);
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final usableH = screenSize.height - keyboardInset;
    final compactVertical = usableH < 380;
    final wideHeader = screenSize.width >= 520;
    final nodes = _filtered;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: screenSize.height < 640 ? 0.94 : 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollCtrl) => LayoutBuilder(
        builder: (ctx, sheetBox) {
          final maxBottomPad =
              (sheetBox.maxHeight - 132).clamp(0.0, keyboardInset);
          return Padding(
            padding: EdgeInsets.only(bottom: maxBottomPad),
            child: Column(
              children: [
                if (compactVertical)
                  const SizedBox.shrink()
                else
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 10, bottom: 4),
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: cs.onSurface.withAlpha(65),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    compactVertical ? 12 : 16,
                    compactVertical ? 8 : 4,
                    compactVertical ? 10 : 12,
                    compactVertical ? 8 : 10,
                  ),
                  child: Row(
                    children: [
                      IosSquircleIcon(
                        icon: Icons.assignment_turned_in_rounded,
                        color: AppTheme.systemMint,
                        size: compactVertical ? 30 : 36,
                        iconSize: compactVertical ? 17 : 20,
                      ),
                      SizedBox(width: compactVertical ? 10 : 12),
                      Expanded(
                        child: compactVertical && wideHeader
                            ? Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Справочник работ и услуг',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: cs.onSurface,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.25,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Выбрано: ${_selected.length}',
                                    style: TextStyle(
                                      color: secondary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Справочник работ и услуг',
                                    maxLines: 2,
                                    softWrap: true,
                                    style: TextStyle(
                                      color: cs.onSurface,
                                      fontSize: compactVertical ? 15.5 : 17,
                                      height: 1.15,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.25,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Выбрано: ${_selected.length}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: secondary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(width: 6),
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
                Divider(
                  height: 0.75,
                  thickness: 0.75,
                  color: AppTheme.glassBorder(context),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    compactVertical ? 12 : 16,
                    compactVertical ? 6 : 10,
                    compactVertical ? 12 : 16,
                    compactVertical ? 6 : 10,
                  ),
                  child: IosSearchBar(
                    controller: _queryCtrl,
                    hintText: 'Поиск работ...',
                    hintColor: hintColor,
                    height: compactVertical ? 40 : 44,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                Expanded(
                  child: nodes.isEmpty
                      ? _emptySearchState(
                          context,
                          scrollCtrl: scrollCtrl,
                          secondary: secondary,
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.only(bottom: 24),
                          itemCount: nodes.length,
                          separatorBuilder: (_, _) => Divider(
                            height: 0.75,
                            thickness: 0.75,
                            indent: 16,
                            endIndent: 16,
                            color: AppTheme.glassBorder(context),
                          ),
                          itemBuilder: (_, i) => _buildNode(nodes[i], 0),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _emptySearchState(
    BuildContext context, {
    required ScrollController scrollCtrl,
    required Color secondary,
  }) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (_, box) {
        final compact = box.maxHeight < 185;
        return SingleChildScrollView(
          controller: scrollCtrl,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 16 : 24,
            vertical: compact ? 8 : 20,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (box.maxHeight - (compact ? 16 : 40))
                  .clamp(0.0, double.infinity),
            ),
            child: Center(
              child: compact
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        IosSquircleIcon(
                          icon: Icons.search_off_rounded,
                          color: secondary,
                          size: 36,
                          iconSize: 20,
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ничего не найдено',
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Попробуйте изменить поисковый запрос',
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.3,
                                  color: secondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IosSquircleIcon(
                          icon: Icons.search_off_rounded,
                          color: secondary,
                          size: 52,
                          iconSize: 26,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Ничего не найдено',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.25,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Попробуйте изменить поисковый запрос',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.4,
                            color: secondary,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNode(_CatalogNode node, int indent) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondary =
        isDark ? const Color(0xFFD1D1D6) : const Color(0xFF3A3A44);
    final narrow = MediaQuery.sizeOf(context).width < 380;
    final leftPad = (16.0 + indent * (narrow ? 12.0 : 16.0)).clamp(12.0, 56.0);
    final accent = AppTheme.accent(context);
    final isExpanded = _expanded.contains(node.code) || _query.isNotEmpty;
    final isSelected = _selected.contains(node.uuid);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () {
            if (node.isParent) {
              setState(() {
                if (_expanded.contains(node.code)) {
                  _expanded.remove(node.code);
                } else {
                  _expanded.add(node.code);
                }
              });
            } else {
              widget.onToggle(node.uuid, node.code, node.title);
              setState(() {
                if (_selected.contains(node.uuid)) {
                  _selected.remove(node.uuid);
                } else {
                  _selected.add(node.uuid);
                }
              });
            }
          },
          child: Padding(
            padding: EdgeInsets.fromLTRB(leftPad, 9, 14, 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: node.isParent
                      ? Icon(
                          isExpanded
                              ? Icons.expand_more_rounded
                              : Icons.chevron_right_rounded,
                          size: 20,
                          color: secondary,
                        )
                      : Icon(
                          isSelected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 20,
                          color: isSelected
                              ? accent
                              : cs.onSurface.withAlpha(155),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        node.code,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: node.isParent ? accent : secondary,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        node.title,
                        softWrap: true,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.3,
                          fontWeight: node.isParent || isSelected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: isSelected ? accent : cs.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (isExpanded && node.children.isNotEmpty)
          for (final child in node.children) _buildNode(child, indent + 1),
      ],
    );
  }
}
