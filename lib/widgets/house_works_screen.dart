// Экран «Перечень работ и услуг» дома.
//
// Открывается из карточки дома (house_form_dialog). Показывает
// раскрывающийся каталог с галочками, поля цены/объёма/количества,
// автозаполнение по характеристикам дома.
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

/// Данные одной работы из перечня дома.
class _WorkItem {
  final String workUuid;
  final String code;
  final String title;
  double? price;
  double? volume;
  int? quantity;
  double? totalCost;
  bool get complete => gisWorkReady(
        price: price?.toString(),
        volume: volume?.toString(),
        quantity: quantity?.toString(),
        total: totalCost?.toString(),
        report: false,
      );

  _WorkItem({
    required this.workUuid,
    required this.code,
    required this.title,
    this.price,
    this.volume,
    this.quantity,
    this.totalCost,
  });

  factory _WorkItem.fromJson(Map<String, dynamic> j) => _WorkItem(
        workUuid: j['work_uuid'] ?? '',
        code: j['code'] ?? j['work_code'] ?? '',
        title: j['title'] ?? '',
        price: (j['price'] as num?)?.toDouble(),
        volume: (j['volume'] as num?)?.toDouble(),
        quantity: j['quantity'] as int?,
        totalCost: (j['total_cost'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'work_uuid': workUuid,
        'price': price,
        'volume': volume,
        'quantity': quantity,
        'total_cost': totalCost,
      };
}

/// Узел каталога работ (плоский список → дерево на клиенте).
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

class HouseWorksScreen extends ConsumerStatefulWidget {
  final int locationId;
  final String houseName;

  const HouseWorksScreen({
    super.key,
    required this.locationId,
    required this.houseName,
  });

  @override
  ConsumerState<HouseWorksScreen> createState() => _HouseWorksScreenState();
}

class _HouseWorksScreenState extends ConsumerState<HouseWorksScreen>
    with RealtimeScreenMixin<HouseWorksScreen> {
  List<_WorkItem> _items = [];
  List<_CatalogNode> _catalogRoots = [];
  Map<String, _CatalogNode> _catalogFlat = {};
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  int _request = 0;
  bool _autoFilling = false;
  String? _error;
  late final LiveConflictController _conflictCtrl;

  @override
  void initState() {
    super.initState();
    _conflictCtrl = LiveConflictController(
      entityType: 'house_work',
      entityId: widget.locationId,
      onAcceptServerData: (data) {
        final rawItems = data['items'];
        if (rawItems is List && mounted) {
          setState(() {
            _items = rawItems
                .map((e) => _WorkItem.fromJson(Map<String, dynamic>.from(e as Map)))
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
      {'house_work'},
      readsFromServer: true,
      onEvents: (_) => _load(silent: true),
      where: (e) {
        if (e.isSystemReload) return true;
        final owner = e.locationId ?? e.changes?['location_id'] ??
            (e.parentType == 'saved_location' ? e.parentId : null);
        if (owner != null && owner.toString() != widget.locationId.toString()) return false;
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
      message: 'Несохранённые изменения перечня работ будут потеряны.',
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
        dio.get('/house-works/${widget.locationId}'),
        dio.get('/house-works/catalog'),
      ]);
      if (!mounted || request != _request) return;
      final worksData = responses[0].data as Map<String, dynamic>;
      final catalogData = responses[1].data as Map<String, dynamic>;

      final items = (worksData['items'] as List)
          .map((e) => _WorkItem.fromJson(e as Map<String, dynamic>))
          .toList();

      final catalogItems =
          (catalogData['items'] as List).cast<Map<String, dynamic>>();

      _buildTree(catalogItems);

      if (_dirty) {
        final version = worksData['updated_at']?.toString();
        if (version == null || version != _conflictCtrl.baseVersion) {
          _conflictCtrl.markDirty('items');
          _conflictCtrl.handleRemoteEvent(RealtimeDomainEvent.fromActionMap({
            'entity_type': 'house_work',
            'entity_id': widget.locationId,
            'action_type': 'update',
            'entity_data': worksData,
          }));
        }
        setState(() => _loading = false);
        return;
      }
      _conflictCtrl.resetDirty(
        newBaseVersion: worksData['updated_at']?.toString(),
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

      // Глубина по числу точек в коде (1. → 1, 1.1. → 2).
      final depth = '.'.allMatches(code).length;

      final node = _CatalogNode(
        code: code,
        title: title,
        uuid: uuid,
        isParent: isParent,
        depth: depth,
      );
      flat[code] = node;

      // Ищем родителя: убираем последний сегмент кода.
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
        _items.add(_WorkItem(
            workUuid: uuid, code: code, title: title, quantity: 12));
      }
      _dirty = true;
    });
  }

  Future<void> _save() async {
    if (_conflictCtrl.hasWarning) return;
    for (final item in _items) {
      if ([item.price, item.volume, item.quantity, item.totalCost]
          .any((v) => v != null && v <= 0)) {
        _toast('Работа ${item.code} — укажите значения больше нуля',
            AppTheme.red(context));
        return;
      }
    }
    ++_request;
    setState(() => _saving = true);
    try {
      final dio = ref.read(dioProvider);
      final body = {'items': _items.map((w) => w.toJson()).toList()};
      final headers = _conflictCtrl.buildConcurrencyHeaders();
      final resp = await dio.put(
        '/house-works/${widget.locationId}',
        data: body,
        options: headers.isNotEmpty ? Options(headers: headers) : null,
      );
      final saved = (resp.data['items'] as List)
          .map((e) => _WorkItem.fromJson(e as Map<String, dynamic>))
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
      _toast('Перечень сохранён', AppTheme.green(context));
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
      // Сначала загрузим характеристики.
      final featResp =
          await dio.get('/house-works/${widget.locationId}/features');
      final features = featResp.data as Map<String, dynamic>;

      // Предложение автозаполнения.
      final resp = await dio.post(
          '/house-works/${widget.locationId}/auto-fill',
          data: features);
      final data = resp.data as Map<String, dynamic>;
      final proposed = (data['items'] as List)
          .map((e) => _WorkItem.fromJson(e as Map<String, dynamic>))
          .toList();
      final warnings = (data['warnings'] as List?)?.cast<String>() ?? [];

      if (!mounted) return;

      final accept = await showDialog<bool>(
        context: context,
        builder: (ctx) => _AutoFillConfirmDialog(
          title: 'Автозаполнение перечня',
          subtitle: widget.houseName,
          iconColor: AppTheme.systemPurple,
          summaryText:
              'Предложено ${proposed.length} работ по характеристикам дома.',
          questionText: 'Заменить текущий перечень?',
          confirmLabel: 'Заменить',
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
    final completeCount = _items.where((w) => w.complete).length;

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
                  'Перечень работ',
                  maxLines: 2,
                  softWrap: true,
                  style: TextStyle(fontSize: 17, height: 1.15),
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Перечень работ'),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: LiveConflictBanner(
              controller: _conflictCtrl,
              entityLabel: 'Перечень работ',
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
                                color: AppTheme.systemPurple,
                              ),
                              IosStatusPill(
                                label: '$completeCount заполнены',
                                color: completeCount == _items.length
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

  Widget _emptyState() {
    return IosEmptyState(
      icon: Icons.checklist_rounded,
      iconColor: AppTheme.systemPurple,
      title: 'Перечень работ пуст',
      subtitle: 'Добавьте работы из справочника ГИС ЖКХ\n'
          'или используйте автозаполнение по характеристикам дома',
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
              padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 88),
              itemCount: _items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = _items[index];
                return _WorkCard(
                  key: ValueKey(item.workUuid),
                  item: item,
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

/// Диалог подтверждения автозаполнения в стиле iOS 27.2.1.
class _AutoFillConfirmDialog extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color iconColor;
  final String summaryText;
  final String questionText;
  final String confirmLabel;
  final List<String> warnings;

  const _AutoFillConfirmDialog({
    required this.title,
    required this.subtitle,
    required this.iconColor,
    required this.summaryText,
    required this.questionText,
    required this.confirmLabel,
    this.warnings = const [],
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
            title: title,
            subtitle: subtitle,
            icon: Icons.auto_fix_high_rounded,
            iconColor: iconColor,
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
                    summaryText,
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
                    questionText,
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
                    child: Text(confirmLabel),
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

/// Карточка одной работы с полями ввода.
class _WorkCard extends StatefulWidget {
  final _WorkItem item;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  const _WorkCard({
    super.key,
    required this.item,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  State<_WorkCard> createState() => _WorkCardState();
}

class _WorkCardState extends State<_WorkCard> {
  late TextEditingController _priceCtrl;
  late TextEditingController _volumeCtrl;
  late TextEditingController _qtyCtrl;
  late TextEditingController _totalCtrl;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _priceCtrl = TextEditingController(text: _fmt(widget.item.price));
    _volumeCtrl = TextEditingController(text: _fmt(widget.item.volume));
    _qtyCtrl =
        TextEditingController(text: widget.item.quantity?.toString() ?? '');
    _totalCtrl = TextEditingController(text: _fmt(widget.item.totalCost));
  }

  String _fmt(double? v) {
    if (v == null) return '';
    final s = v.toString();
    if (s.endsWith('.0')) return s.substring(0, s.length - 2);
    return s;
  }

  @override
  void didUpdateWidget(covariant _WorkCard old) {
    super.didUpdateWidget(old);
    if (old.item != widget.item) {
      _priceCtrl.text = _fmt(widget.item.price);
      _volumeCtrl.text = _fmt(widget.item.volume);
      _qtyCtrl.text = widget.item.quantity?.toString() ?? '';
      _totalCtrl.text = _fmt(widget.item.totalCost);
    }
  }

  void _apply() {
    final item = widget.item;
    item.price = double.tryParse(_priceCtrl.text);
    item.volume = double.tryParse(_volumeCtrl.text);
    item.quantity = int.tryParse(_qtyCtrl.text);
    item.totalCost = double.tryParse(_totalCtrl.text);
    // Режим «Итого»: цена и объём не нужны.
    if (item.totalCost != null && item.totalCost! > 0) {
      item.price = null;
      item.volume = null;
      _priceCtrl.text = '';
      _volumeCtrl.text = '';
    }
    setState(() {});
    widget.onChanged();
  }

  String? _summaryPreview() {
    final item = widget.item;
    if (item.totalCost != null && item.totalCost! > 0) {
      return 'Итого: ${_fmt(item.totalCost)}';
    }
    final parts = <String>[];
    if (item.price != null) parts.add('цена ${_fmt(item.price)}');
    if (item.volume != null) parts.add('объём ${_fmt(item.volume)}');
    if (item.quantity != null) parts.add('кол-во ${item.quantity}');
    if (parts.isEmpty) return null;
    return parts.join(' · ');
  }

  @override
  void dispose() {
    _priceCtrl.dispose();
    _volumeCtrl.dispose();
    _qtyCtrl.dispose();
    _totalCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final item = widget.item;
    final preview = _summaryPreview();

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
                  item.complete
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 21,
                  color: item.complete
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
                        fontWeight: FontWeight.w500,
                        height: 1.3,
                        color: cs.onSurface,
                      ),
                      maxLines: _expanded ? 10 : 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (!_expanded && preview != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        preview,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurface.withAlpha(135),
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
          if (_expanded) ...[
            const SizedBox(height: 12),
            Divider(
              height: 0.75,
              thickness: 0.75,
              color: AppTheme.glassBorder(context),
            ),
            const SizedBox(height: 12),
            // Режим «Цена × Объём × Кол-во»
            Row(
              children: [
                Expanded(child: _field('Цена', _priceCtrl, GisWorkNumber.price)),
                const SizedBox(width: 8),
                Expanded(child: _field('Объём', _volumeCtrl, GisWorkNumber.volume)),
                const SizedBox(width: 8),
                SizedBox(width: 82, child: _field('Кол-во', _qtyCtrl, GisWorkNumber.quantity)),
              ],
            ),
            const SizedBox(height: 10),
            // Или «Итого»
            Row(
              children: [
                Expanded(
                  child:
                      _field('Итого-стоимость', _totalCtrl, GisWorkNumber.total),
                ),
                const SizedBox(width: 8),
                const Expanded(child: SizedBox()),
                const SizedBox(width: 90),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Цена×Объём×Кол-во — или Итого отдельно',
              style: TextStyle(
                fontSize: 11.5,
                color: cs.onSurface.withAlpha(120),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl, GisWorkNumber number) {
    return TextField(
      controller: ctrl,
      keyboardType: TextInputType.numberWithOptions(decimal: number.fraction > 0),
      inputFormatters: [number.formatter],
      onChanged: (_) => _apply(),
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        errorText: ctrl.text.isNotEmpty && double.tryParse(ctrl.text) == 0
            ? 'Больше 0'
            : null,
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
    final filtered = _filtered(widget.roots);

    return DraggableScrollableSheet(
      initialChildSize: screenSize.height < 640 ? 0.94 : 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => LayoutBuilder(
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
                        icon: Icons.checklist_rounded,
                        color: AppTheme.systemPurple,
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
                    controller: _searchController,
                    hintText: 'Поиск работы...',
                    hintColor: hintColor,
                    height: compactVertical ? 40 : 44,
                    onChanged: (v) =>
                        setState(() => _searchQuery = v.toLowerCase()),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? _emptySearchState(
                          context,
                          scrollController: scrollController,
                          secondary: secondary,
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
        },
      ),
    );
  }

  Widget _emptySearchState(
    BuildContext context, {
    required ScrollController scrollController,
    required Color secondary,
  }) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (_, box) {
        final compact = box.maxHeight < 185;
        return SingleChildScrollView(
          controller: scrollController,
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
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 20,
                          color: selected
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
