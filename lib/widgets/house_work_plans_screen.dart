// Экран «Планирование работ и услуг» дома.
//
// Открывается из карточки дома (house_form_dialog). Показывает
// план работ: для каждой работы — значения по месяцам (дата/кол-во),
// автозаполнение по характеристикам дома.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/base_api_service.dart';
import '../services/realtime_event_bus.dart';
import '../utils/app_theme.dart';
import '../utils/realtime_screen_mixin.dart';
import 'ios_ui.dart';
import 'live_conflict_guard.dart';

/// Данные одной работы плана.
class _PlanItem {
  final String workUuid;
  final String code;
  final String title;
  final Map<int, String?> months; // month_number -> value

  _PlanItem({
    required this.workUuid,
    required this.code,
    required this.title,
    Map<int, String?>? months,
  }) : months = months ?? {};

  factory _PlanItem.fromJson(Map<String, dynamic> j) {
    final monthsRaw = j['months'] as Map<String, dynamic>? ?? {};
    final months = <int, String?>{};
    for (final e in monthsRaw.entries) {
      final m = int.tryParse(e.key);
      if (m != null) months[m] = e.value?.toString();
    }
    return _PlanItem(
      workUuid: j['work_uuid'] ?? '',
      code: j['code'] ?? j['work_code'] ?? '',
      title: j['title'] ?? '',
      months: months,
    );
  }

  Map<String, dynamic> toJson() => {
        'work_uuid': workUuid,
        'months': [
          for (final e in months.entries)
            if (e.value != null && e.value!.isNotEmpty)
              {'month': e.key, 'value': e.value},
        ],
      };

  int get filledMonthsCount =>
      months.values.where((v) => v != null && v.isNotEmpty).length;

  bool get hasData => filledMonthsCount > 0;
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

class HouseWorkPlansScreen extends ConsumerStatefulWidget {
  final int locationId;
  final String houseName;

  const HouseWorkPlansScreen({
    super.key,
    required this.locationId,
    required this.houseName,
  });

  @override
  ConsumerState<HouseWorkPlansScreen> createState() =>
      _HouseWorkPlansScreenState();
}

class _HouseWorkPlansScreenState extends ConsumerState<HouseWorkPlansScreen>
    with RealtimeScreenMixin<HouseWorkPlansScreen> {
  List<_PlanItem> _items = [];
  List<_CatalogNode> _catalogRoots = [];
  Map<String, _CatalogNode> _catalogFlat = {};
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  int _request = 0;
  bool _autoFilling = false;
  String? _error;
  late int _year;
  List<int> _templateMonths = [];
  late final LiveConflictController _conflictCtrl;

  @override
  void initState() {
    super.initState();
    _year = DateTime.now().year;
    _conflictCtrl = LiveConflictController(
      entityType: 'work_plan',
      entityId: widget.locationId,
      onAcceptServerData: (data) {
        final rawItems = data['items'];
        final dataYear = data['year'];
        if (rawItems is List &&
            (dataYear == null || dataYear == _year) &&
            mounted) {
          setState(() {
            _items = rawItems
                .map((e) => _PlanItem.fromJson(Map<String, dynamic>.from(e as Map)))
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
      {'house_work', 'work_plan'},
      readsFromServer: true,
      onEvents: (_) => _load(silent: true),
      where: (e) {
        if (e.isSystemReload) return true;
        final owner = e.locationId ?? e.changes?['location_id'] ??
            (e.parentType == 'saved_location' ? e.parentId : null);
        if (owner != null && owner.toString() != widget.locationId.toString()) return false;
        final year = e.entityData?['year'] ?? e.changes?['year'];
        if (year != null && year.toString() != _year.toString()) return false;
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
      message: 'Несохранённые изменения плана работ будут потеряны.',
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
        dio.get('/work-plans/${widget.locationId}',
            queryParameters: {'year': _year}),
        dio.get('/house-works/catalog'),
      ]);
      if (!mounted || request != _request) return;
      final plansData = responses[0].data as Map<String, dynamic>;
      final catalogData = responses[1].data as Map<String, dynamic>;

      final items = (plansData['items'] as List)
          .map((e) => _PlanItem.fromJson(e as Map<String, dynamic>))
          .toList();

      final catalogItems =
          (catalogData['items'] as List).cast<Map<String, dynamic>>();

      _buildTree(catalogItems);
      _templateMonths = (plansData['template_months'] as List?)?.cast<int>() ?? [];

      if (_dirty) {
        final version = plansData['updated_at']?.toString();
        if (version == null || version != _conflictCtrl.baseVersion) {
          _conflictCtrl.markDirty('items');
          _conflictCtrl.handleRemoteEvent(RealtimeDomainEvent.fromActionMap({
            'entity_type': 'work_plan',
            'entity_id': widget.locationId,
            'action_type': 'update',
            'entity_data': plansData,
          }));
        }
        setState(() => _loading = false);
        return;
      }
      _conflictCtrl.resetDirty(
        newBaseVersion: plansData['updated_at']?.toString(),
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
        _items.add(_PlanItem(workUuid: uuid, code: code, title: title));
      }
      _dirty = true;
    });
  }

  Future<void> _save() async {
    if (_conflictCtrl.hasWarning) return;
    ++_request;
    setState(() => _saving = true);
    try {
      final dio = ref.read(dioProvider);
      final body = {
        'year': _year,
        'items': _items.map((w) => w.toJson()).toList(),
      };
      final headers = _conflictCtrl.buildConcurrencyHeaders();
      final resp = await dio.put(
        '/work-plans/${widget.locationId}',
        data: body,
        options: headers.isNotEmpty ? Options(headers: headers) : null,
      );
      final saved = (resp.data['items'] as List)
          .map((e) => _PlanItem.fromJson(e as Map<String, dynamic>))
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
      _toast('План сохранён', AppTheme.green(context));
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
        '/work-plans/${widget.locationId}/auto-fill',
        data: {
          'year': _year,
          if (_templateMonths.isNotEmpty) 'months': _templateMonths,
        },
      );
      final data = resp.data as Map<String, dynamic>;
      final proposed = (data['items'] as List)
          .map((e) => _PlanItem.fromJson(e as Map<String, dynamic>))
          .toList();
      final warnings = (data['warnings'] as List?)?.cast<String>() ?? [];

      if (!mounted) return;

      final accept = await showDialog<bool>(
        context: context,
        builder: (ctx) => _PlanAutoFillDialog(
          year: _year,
          houseName: widget.houseName,
          proposedCount: proposed.length,
          warnings: warnings,
        ),
      );

      if (accept == true && mounted) {
        setState(() {
          _items = proposed;
          _dirty = true;
          _autoFilling = false;
        });
      } else {
        if (mounted) setState(() => _autoFilling = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _autoFilling = false);
      _toast(_errorText(e), AppTheme.red(context));
    }
  }

  Future<void> _changeYear(int delta) async {
    if (_saving || _autoFilling || !await _confirmLeave() || !mounted) return;
    _year += delta;
    _templateMonths = [];
    _dirty = false;
    _load();
  }

  Future<void> _pickYear() async {
    if (_loading || _saving || _autoFilling) return;
    final firstYear = _year < 2000 ? _year : 2000;
    final lastYear = _year > 2100 ? _year : 2100;
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) {
        final screenH = MediaQuery.sizeOf(ctx).height;
        final pickerH = (screenH * 0.55).clamp(160.0, 300.0);
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          title: const Text('Выберите год'),
          content: SizedBox(
            width: 300,
            height: pickerH,
            child: YearPicker(
              firstDate: DateTime(firstYear),
              lastDate: DateTime(lastYear),
              selectedDate: DateTime(_year),
              onChanged: (dt) => Navigator.of(ctx).pop(dt.year),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Отмена'),
            ),
          ],
        );
      },
    );
    if (!mounted || picked == null || picked == _year) return;
    await _changeYear(picked - _year);
  }

  void _toast(String text, Color color) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _errorText(dynamic e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data.containsKey('detail')) {
        return data['detail'].toString();
      }
      return e.message ?? 'Ошибка сети';
    }
    return e.toString();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final filledCount = _items.where((w) => w.hasData).length;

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
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('План работ'),
            const SizedBox(height: 1),
            Text(
              widget.houseName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFFC7C7CC)
                    : const Color(0xFF484850),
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
          preferredSize: const Size.fromHeight(0.75),
          child: Container(
            height: 0.75,
            color: AppTheme.glassBorder(context),
          ),
        ),
      ),
      body: Column(
        children: [
          _yearSelector(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: LiveConflictBanner(
              controller: _conflictCtrl,
              entityLabel: 'План работ',
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _errorState()
                    : _items.isEmpty
                        ? _emptyState()
                        : _buildList(),
          ),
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
                                color: AppTheme.systemIndigo,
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

  Widget _errorState() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final secondary =
        isDark ? const Color(0xFFD1D1D6) : const Color(0xFF3A3A44);
    final red = AppTheme.red(context);

    return LayoutBuilder(
      builder: (ctx, box) {
        final compact = box.maxHeight < 260;
        final retryBtn = FilledButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Повторить'),
        );

        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 16 : 24,
            vertical: compact ? 10 : 20,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (box.maxHeight - (compact ? 20 : 40))
                  .clamp(0.0, double.infinity),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: compact ? 520 : 400),
                child: compact
                    ? IosGlassCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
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
                                      color: cs.onSurface,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.25,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _error!,
                              softWrap: true,
                              style: TextStyle(
                                color: secondary,
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: retryBtn,
                            ),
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
                          const SizedBox(height: 14),
                          Text(
                            'Ошибка загрузки',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: cs.onSurface,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            softWrap: true,
                            style: TextStyle(
                              color: secondary,
                              fontSize: 14,
                              height: 1.42,
                            ),
                          ),
                          const SizedBox(height: 18),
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

  Widget _yearSelector() {
    final cs = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14.0;
    final tightYear = width < 360 && textScale > 1.25;
    final hPad = AppTheme.pageHorizontalPadding(width);

    return IosAdaptiveBody(
      maxWidth: 1040,
      addDesktopPadding: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 4),
        child: IosGlassCard(
          padding: EdgeInsets.symmetric(
            horizontal: tightYear ? 6 : 10,
            vertical: 8,
          ),
          child: Row(
            children: [
              IosCircleIconButton(
                icon: Icons.chevron_left_rounded,
                tooltip: 'Предыдущий год',
                onPressed: _loading ? null : () => _changeYear(-1),
              ),
              Expanded(
                child: Center(
                  child: Material(
                    type: MaterialType.transparency,
                    child: Tooltip(
                      message: 'Выбрать год',
                      child: InkWell(
                        key: const ValueKey('work_plan_year_picker_btn'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: (_loading || _saving || _autoFilling)
                            ? null
                            : _pickYear,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 40),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: tightYear ? 4 : 10,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.calendar_month_rounded,
                                  size: tightYear ? 16 : 18,
                                  color: AppTheme.systemIndigo,
                                ),
                                SizedBox(width: tightYear ? 4 : 6),
                                Flexible(
                                  child: Text(
                                    '$_year год',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: tightYear ? 14.5 : 16,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                ),
                                if (!tightYear) ...[
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.arrow_drop_down_rounded,
                                    size: 20,
                                    color: cs.onSurface.withAlpha(170),
                                  ),
                                ],
                                if (!_loading && _error == null) ...[
                                  SizedBox(width: tightYear ? 4 : 6),
                                  IosStatusPill(
                                    label: '${_items.length}',
                                    color: AppTheme.systemIndigo,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IosCircleIconButton(
                icon: Icons.chevron_right_rounded,
                tooltip: 'Следующий год',
                onPressed: _loading ? null : () => _changeYear(1),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState() {
    return IosEmptyState(
      icon: Icons.calendar_month_rounded,
      iconColor: AppTheme.systemIndigo,
      title: 'План работ на $_year год пуст',
      subtitle: 'Добавьте работы из справочника ГИС ЖКХ\n'
          'или используйте автозаполнение',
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

  Widget _buildList() {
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
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = _items[index];
                return _PlanCard(
                  key: ValueKey('${item.workUuid}_$_year'),
                  item: item,
                  year: _year,
                  templateMonths: _templateMonths,
                  onChanged: () => setState(() => _dirty = true),
                  onRemove: () {
                    setState(() {
                      _items.removeAt(index);
                      _dirty = true;
                    });
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }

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
      builder: (ctx) => _CatalogPicker(
        roots: _catalogRoots,
        flat: _catalogFlat,
        selectedUuids: _selectedUuids,
        onToggle: (uuid, code, title) {
          _toggleWork(uuid, code, title);
        },
      ),
    );
  }
}

/// Диалог подтверждения автозаполнения плана в стиле iOS 27.2.1.
class _PlanAutoFillDialog extends StatelessWidget {
  final int year;
  final String houseName;
  final int proposedCount;
  final List<String> warnings;

  const _PlanAutoFillDialog({
    required this.year,
    required this.houseName,
    required this.proposedCount,
    required this.warnings,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final orange = AppTheme.orange(context);

    return IosDialogShell(
      maxWidth: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IosSheetHeader(
            showHandle: false,
            title: 'Автозаполнение плана',
            subtitle: '$year год · $houseName',
            icon: Icons.auto_fix_high_rounded,
            iconColor: AppTheme.systemIndigo,
            onClose: () => Navigator.pop(context, false),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Предложено $proposedCount работ на $year год.',
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.4,
                      color: cs.onSurface,
                    ),
                  ),
                  if (warnings.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    IosGlassCard(
                      borderRadius: AppTheme.fieldCornerRadius,
                      tintColor: orange,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (int i = 0; i < warnings.length; i++) ...[
                            if (i > 0) const SizedBox(height: 6),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.warning_amber_rounded,
                                    size: 16, color: orange),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    warnings[i],
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.35,
                                      color: cs.onSurface.withAlpha(215),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Заменить текущий план?',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                    ),
                  ),
                ],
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
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Отмена'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Заменить'),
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

/// Карточка одной работы плана с полями ввода по месяцам.
class _PlanCard extends StatefulWidget {
  final List<int> templateMonths;
  final _PlanItem item;
  final int year;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  const _PlanCard({
    required this.templateMonths,
    super.key,
    required this.item,
    required this.year,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  State<_PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends State<_PlanCard> {
  final Map<int, TextEditingController> _controllers = {};
  bool _expanded = false;

  static const _monthNames = [
    'Янв', 'Фев', 'Мар', 'Апр', 'Май', 'Июн',
    'Июл', 'Авг', 'Сен', 'Окт', 'Ноя', 'Дек',
  ];

  static const _monthFullNames = [
    'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
    'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
  ];

  static final _fullDateRe = RegExp(r'^(\d{2})\.(\d{2})\.(\d{4})$');

  static String _formatDay(int year, int month, int day) =>
      '${day.toString().padLeft(2, '0')}.'
      '${month.toString().padLeft(2, '0')}.$year';

  static DateTime? _parseFullDate(String raw) {
    final m = _fullDateRe.firstMatch(raw.trim());
    if (m == null) return null;
    final d = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final y = int.parse(m.group(3)!);
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, mo, d);
    if (dt.year != y || dt.month != mo || dt.day != d) return null;
    return dt;
  }

  static List<String> _extractFullDateTokens(String raw) {
    final out = <String>[];
    for (final part in raw.split(';')) {
      final token = part.trim();
      if (_parseFullDate(token) != null) {
        out.add(token);
      }
    }
    return out;
  }

  void _removeDateToken(int month, String tokenToRemove) {
    final raw = _controllers[month]!.text;
    var removed = false;
    final remaining = <String>[];
    for (final part in raw.split(';')) {
      final trimmed = part.trim();
      if (trimmed.isEmpty) continue;
      if (!removed && trimmed == tokenToRemove) {
        removed = true;
        continue;
      }
      remaining.add(trimmed);
    }
    _controllers[month]!.text = remaining.join(';');
    _apply(month);
  }

  Future<void> _pickMonthDates(int month) async {
    final raw = _controllers[month]!.text.trim();
    final initialDays = <int>{};
    final otherTokens = <String>[];
    final isNumeric = RegExp(r'^\d{1,2}$').hasMatch(raw);

    if (raw.isNotEmpty && !isNumeric) {
      for (final part in raw.split(';')) {
        final token = part.trim();
        if (token.isEmpty) continue;
        final dt = _parseFullDate(token);
        if (dt != null && dt.year == widget.year && dt.month == month) {
          initialDays.add(dt.day);
        } else {
          otherTokens.add(token);
        }
      }
    }

    final result = await showDialog<List<int>>(
      context: context,
      builder: (ctx) => _MonthMultiDateDialog(
        year: widget.year,
        month: month,
        monthName: _monthFullNames[month - 1],
        initialDays: initialDays,
        existingNumeric: isNumeric ? raw : null,
      ),
    );
    if (!mounted || result == null) return;

    final formatted = [
      ...otherTokens,
      for (final day in result) _formatDay(widget.year, month, day),
    ];
    _controllers[month]!.text = formatted.join(';');
    _apply(month);
  }

  @override
  void initState() {
    super.initState();
    for (int m = 1; m <= 12; m++) {
      _controllers[m] =
          TextEditingController(text: widget.item.months[m] ?? '');
    }
  }

  @override
  void didUpdateWidget(covariant _PlanCard old) {
    super.didUpdateWidget(old);
    if (old.item != widget.item || old.year != widget.year) {
      for (int m = 1; m <= 12; m++) {
        _controllers[m]!.text = widget.item.months[m] ?? '';
      }
    }
  }

  void _apply(int month) {
    final text = _controllers[month]!.text.trim();
    widget.item.months[month] = text.isEmpty ? null : text;
    setState(() {});
    widget.onChanged();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Краткое описание заполненных месяцев.
  String _summary() {
    final filled = <String>[];
    for (int m = 1; m <= 12; m++) {
      final v = widget.item.months[m];
      if (v != null && v.isNotEmpty) {
        filled.add(_monthNames[m - 1]);
      }
    }
    if (filled.isEmpty) return 'нет данных';
    return filled.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final item = widget.item;
    final filledMonths = item.filledMonthsCount;
    final excluded = filledMonths > 0 &&
        widget.templateMonths.isNotEmpty &&
        !widget.templateMonths.any((m) => item.months[m]?.isNotEmpty == true);

    return IosGlassCard(
      onTap: () => setState(() => _expanded = !_expanded),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  item.hasData
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 21,
                  color: item.hasData
                      ? AppTheme.green(context)
                      : cs.onSurface.withAlpha(80),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (item.code.isNotEmpty) ...[
                          Text(
                            item.code,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accent(context),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        IosStatusPill(
                          label: '$filledMonths/12 мес.',
                          color: item.hasData
                              ? AppTheme.green(context)
                              : cs.onSurfaceVariant,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        height: 1.3,
                        color: cs.onSurface,
                      ),
                      maxLines: _expanded ? 10 : 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (!_expanded) ...[
                      const SizedBox(height: 3),
                      Text(
                        _summary(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFFC7C7CC)
                              : const Color(0xFF484850),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                _expanded
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                size: 20,
                color: cs.onSurface.withAlpha(120),
              ),
              const SizedBox(width: 6),
              IosCircleIconButton(
                icon: Icons.delete_outline_rounded,
                tooltip: 'Удалить',
                iconColor: AppTheme.red(context),
                size: 30,
                iconSize: 16,
                onPressed: widget.onRemove,
              ),
            ],
          ),
          if (excluded)
            Text(
              'Работа не попадёт в файл. Заполните хотя бы один месяц периода шаблона.',
              style: TextStyle(fontSize: 12, color: AppTheme.orange(context)),
            ),
          if (_expanded) ...[
            const SizedBox(height: 12),
            Divider(
              height: 0.75,
              thickness: 0.75,
              color: AppTheme.glassBorder(context),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final textScale =
                    MediaQuery.textScalerOf(context).scale(14) / 14.0;
                final effectiveWidth = constraints.maxWidth / textScale;
                final cols = effectiveWidth >= 780
                    ? 3
                    : effectiveWidth >= 480
                        ? 2
                        : 1;
                final rows = 12 ~/ cols;
                return Column(
                  children: [
                    for (int row = 0; row < rows; row++) ...[
                      if (row > 0) const SizedBox(height: 8),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (int col = 0; col < cols; col++) ...[
                            if (col > 0) const SizedBox(width: 10),
                            Expanded(
                              child: _monthField(row * cols + col + 1),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            Text(
              'Число (0-99) или даты ДД.ММ.ГГГГ через ;'
              '${widget.templateMonths.isNotEmpty && widget.templateMonths.length < 12 ? '\nВыгружаемые месяцы — ${widget.templateMonths.map((m) => _monthNames[m - 1]).join(', ')}' : ''}',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFFC7C7CC)
                    : const Color(0xFF484850),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _monthField(int month) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final secondaryText =
        isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
    final hintColor =
        isDark ? const Color(0xFFA8A8B0) : const Color(0xFF5A5A64);
    final accent = AppTheme.accent(context);
    final raw = _controllers[month]!.text;
    final filled = raw.trim().isNotEmpty;
    final dates = _extractFullDateTokens(raw);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(minWidth: 38 * textScale),
              child: Text(
                _monthNames[month - 1],
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: filled ? accent : secondaryText,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                key: ValueKey('work_plan_month_field_$month'),
                controller: _controllers[month],
                onChanged: (_) => _apply(month),
                minLines: 1,
                maxLines: null,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: '0–99 или даты',
                  hintStyle: TextStyle(fontSize: 12, color: hintColor),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      AppTheme.fieldCornerRadius,
                    ),
                  ),
                  suffixIcon: IconButton(
                    key: ValueKey('work_plan_month_cal_$month'),
                    tooltip: 'Выбрать даты: ${_monthFullNames[month - 1]}',
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 38,
                    ),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.calendar_today_rounded,
                      size: 17,
                      color: filled ? accent : secondaryText,
                    ),
                    onPressed: () => _pickMonthDates(month),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (dates.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final token in dates)
                  InputChip(
                    key: ValueKey('work_plan_date_chip_${month}_$token'),
                    label: Text(
                      token,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                    deleteIcon: const Icon(Icons.close_rounded, size: 15),
                    deleteButtonTooltipMessage: 'Убрать дату $token',
                    onDeleted: () => _removeDateToken(month, token),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: accent.withAlpha(isDark ? 42 : 22),
                    side: BorderSide(color: accent.withAlpha(isDark ? 110 : 80)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Диалог выбора нескольких дат одного месяца для плана работ.
class _MonthMultiDateDialog extends StatefulWidget {
  final int year;
  final int month;
  final String monthName;
  final Set<int> initialDays;
  final String? existingNumeric;

  const _MonthMultiDateDialog({
    required this.year,
    required this.month,
    required this.monthName,
    required this.initialDays,
    this.existingNumeric,
  });

  @override
  State<_MonthMultiDateDialog> createState() => _MonthMultiDateDialogState();
}

class _MonthMultiDateDialogState extends State<_MonthMultiDateDialog> {
  static const _weekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
  late final Set<int> _selectedDays;

  @override
  void initState() {
    super.initState();
    _selectedDays = Set<int>.from(widget.initialDays);
  }

  String _fmt(int day) =>
      '${day.toString().padLeft(2, '0')}.'
      '${widget.month.toString().padLeft(2, '0')}.${widget.year}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final secondaryText =
        isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
    final accent = AppTheme.accent(context);

    final daysInMonth = DateUtils.getDaysInMonth(widget.year, widget.month);
    final leadingBlanks = DateTime(widget.year, widget.month, 1).weekday - 1;
    final totalCells = leadingBlanks + daysInMonth;
    final rowCount = (totalCells + 6) ~/ 7;
    final sortedDays = _selectedDays.toList()..sort();
    final canApply = widget.existingNumeric == null || _selectedDays.isNotEmpty;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      titlePadding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${widget.monthName} ${widget.year}'),
          const SizedBox(height: 2),
          Text(
            'Выберите одну или несколько дат',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w400,
              color: secondaryText,
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.existingNumeric != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Сейчас указано число: ${widget.existingNumeric}. Выбор дат заменит его.',
                      style: TextStyle(fontSize: 12, color: secondaryText),
                    ),
                  ),
                ],
                Row(
                  children: [
                    for (final wd in _weekdays)
                      Expanded(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              wd,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: secondaryText,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                for (int r = 0; r < rowCount; r++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        for (int c = 0; c < 7; c++)
                          Expanded(
                            child: Builder(
                              builder: (_) {
                                final idx = r * 7 + c;
                                final day = idx - leadingBlanks + 1;
                                if (day < 1 || day > daysInMonth) {
                                  return const SizedBox(height: 36);
                                }
                                final selected = _selectedDays.contains(day);
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 1.5,
                                  ),
                                  child: Material(
                                    color: selected
                                        ? accent
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                    child: InkWell(
                                      key: ValueKey('month_cal_day_$day'),
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () => setState(() {
                                        if (selected) {
                                          _selectedDays.remove(day);
                                        } else {
                                          _selectedDays.add(day);
                                        }
                                      }),
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minHeight: 36,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 4,
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          '$day',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: selected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: selected
                                                ? Colors.white
                                                : cs.onSurface,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                if (sortedDays.isEmpty)
                  Text(
                    'Даты не выбраны',
                    style: TextStyle(fontSize: 12, color: secondaryText),
                  )
                else
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final day in sortedDays)
                        InputChip(
                          label: Text(
                            _fmt(day),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface,
                            ),
                          ),
                          deleteIcon: const Icon(Icons.close_rounded, size: 15),
                          onDeleted: () =>
                              setState(() => _selectedDays.remove(day)),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          backgroundColor: accent.withAlpha(isDark ? 42 : 22),
                          side: BorderSide(
                            color: accent.withAlpha(isDark ? 110 : 80),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (_selectedDays.isNotEmpty)
          TextButton(
            key: const ValueKey('month_cal_clear_btn'),
            onPressed: () => setState(() => _selectedDays.clear()),
            child: const Text('Очистить'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          key: const ValueKey('month_cal_apply_btn'),
          onPressed: canApply
              ? () => Navigator.of(context).pop(sortedDays)
              : null,
          child: const Text('Применить'),
        ),
      ],
    );
  }
}

/// Пикер каталога работ — модальный bottom sheet с деревом.
class _CatalogPicker extends StatefulWidget {
  final List<_CatalogNode> roots;
  final Map<String, _CatalogNode> flat;
  final Set<String> selectedUuids;
  final void Function(String uuid, String code, String title) onToggle;

  const _CatalogPicker({
    required this.roots,
    required this.flat,
    required this.selectedUuids,
    required this.onToggle,
  });

  @override
  State<_CatalogPicker> createState() => _CatalogPickerState();
}

class _CatalogPickerState extends State<_CatalogPicker> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  final Set<String> _expanded = {};
  late Set<String> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set<String>.from(widget.selectedUuids);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<_CatalogNode> _filtered(List<_CatalogNode> nodes) {
    if (_searchQuery.isEmpty) return nodes;
    return _filterTree(nodes);
  }

  List<_CatalogNode> _filterTree(List<_CatalogNode> nodes) {
    final result = <_CatalogNode>[];
    for (final node in nodes) {
      final titleMatch = node.title.toLowerCase().contains(_searchQuery) ||
          node.code.toLowerCase().contains(_searchQuery);
      final childMatches = _filterTree(node.children);
      if (titleMatch || childMatches.isNotEmpty) {
        result.add(_CatalogNode(
          code: node.code,
          title: node.title,
          uuid: node.uuid,
          isParent: node.isParent,
          depth: node.depth,
          children: childMatches.isNotEmpty ? childMatches : node.children,
        ));
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final filtered = _filtered(widget.roots);
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Column(
        children: [
          IosSheetHeader(
            title: 'Справочник работ и услуг',
            subtitle: 'Выбрано: ${_selected.length}',
            icon: Icons.calendar_month_rounded,
            iconColor: AppTheme.systemIndigo,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: IosSearchBar(
              controller: _searchController,
              hintText: 'Поиск работы...',
              onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? IosEmptyState(
                    icon: Icons.search_off_rounded,
                    iconColor: cs.onSurfaceVariant,
                    title: 'Ничего не найдено',
                    subtitle: 'Попробуйте изменить поисковый запрос',
                  )
                : ListView.separated(
                    controller: scrollController,
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 0.75,
                      thickness: 0.75,
                      indent: 16,
                      endIndent: 16,
                      color: AppTheme.glassBorder(context),
                    ),
                    itemBuilder: (ctx, i) => _buildNode(filtered[i], 0),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildNode(_CatalogNode node, int indent) {
    final cs = Theme.of(context).colorScheme;
    final accent = AppTheme.accent(context);
    final isExpanded =
        _expanded.contains(node.code) || _searchQuery.isNotEmpty;
    final selected = _selected.contains(node.uuid);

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
            padding: EdgeInsets.fromLTRB(16.0 + indent * 16, 9, 14, 9),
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
                          color: cs.onSurface.withAlpha(130),
                        )
                      : Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 20,
                          color: selected ? accent : cs.onSurface.withAlpha(85),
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
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: node.isParent
                              ? accent
                              : cs.onSurface.withAlpha(140),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        node.title,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.3,
                          fontWeight: node.isParent || selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: selected ? accent : cs.onSurface,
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
