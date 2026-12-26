import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/gis_details_models.dart';
import '../models/permission_key.dart';
import '../providers/offline_edit_permission.dart';
import '../services/permission_service.dart';
import '../services/gis_details_service.dart';
import '../utils/app_theme.dart';
import '../utils/error_message_mapper.dart';
import '../utils/gis_validators.dart';
import '../utils/realtime_screen_mixin.dart';
import '../widgets/ios_ui.dart';
import '../widgets/live_conflict_guard.dart';
import '../widgets/select_with_custom_input.dart';

/// Расширенные сведения ГИС ЖКХ для одного объекта.
class GisParamsScreen extends ConsumerStatefulWidget {
  final String groupKey;
  final String ownerType;
  final int ownerId;
  final String ownerTitle;

  const GisParamsScreen({
    super.key,
    required this.groupKey,
    required this.ownerType,
    required this.ownerId,
    required this.ownerTitle,
  });

  @override
  ConsumerState<GisParamsScreen> createState() => _GisParamsScreenState();
}

class _GisParamsScreenState extends ConsumerState<GisParamsScreen>
    with RealtimeScreenMixin<GisParamsScreen> {
  final Map<String, String> _values = {};
  Map<String, String> _initial = {};

  bool _loading = true;
  bool _saving = false;
  int _loadRequest = 0;
  bool _refreshPending = false;
  String? _error;
  String _search = '';
  bool _onlyFilled = false;
  final Set<String> _expanded = {};
  final _scroll = ScrollController();
  final _searchCtrl = TextEditingController();
  late final LiveConflictController _conflictCtrl;

  bool get _dirty {
    if (_values.length != _initial.length) return true;
    for (final entry in _values.entries) {
      if (_initial[entry.key] != entry.value) return true;
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _conflictCtrl = LiveConflictController(
      entityType: 'gis_parameter',
      entityId: widget.ownerId,
      detectChanges: true,
      readCurrentValues: () => {
        for (final key in {..._values.keys, ..._initial.keys}) key: _values[key],
      },
      onCleanPatch: (patch) {
        if (!mounted) return;
        setState(() {
          for (final entry in patch.entries) {
            if (entry.value == null || entry.value == '') {
              _values.remove(entry.key);
            } else {
              _values[entry.key] = entry.value.toString();
            }
          }
        });
      },
      onAcceptServerData: (_) => _load(silent: false),
    );
    _load();
    subscribeRealtime(
      {'gis_parameter'},
      readsFromServer: true,
      onEvents: (_) {
        if (_saving) {
          _refreshPending = true;
        } else {
          _load(silent: !_loading);
        }
      },
      where: (e) {
        if (e.isBulkReload) return true;
        final group = e.changes?['group_key'];
        final owner = e.changes?['owner_type'];
        if (group != null && group != widget.groupKey) return false;
        if (owner != null && owner != widget.ownerType) return false;
        return e.affectsId(widget.ownerId) ||
            e.parentId == widget.ownerId ||
            (widget.ownerType == 'house' && e.locationId == widget.ownerId);
      },
    );
  }

  @override
  void dispose() {
    _conflictCtrl.dispose();
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  static String? _latestServerTimestamp(Iterable<GisParamValue> rows) {
    DateTime? bestDt;
    String? bestRaw;
    for (final r in rows) {
      final raw = r.updatedAt;
      if (raw == null || raw.isEmpty) continue;
      final dt = DateTime.tryParse(raw)?.toUtc();
      if (dt != null && (bestDt == null || dt.isAfter(bestDt))) {
        bestDt = dt;
        bestRaw = raw;
      } else {
        bestRaw ??= raw;
      }
    }
    return bestRaw;
  }

  Future<void> _load({bool silent = false}) async {
    final request = ++_loadRequest;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final service = ref.read(gisDetailsServiceProvider);
      final saved = await service.getParams(
        ownerType: widget.ownerType,
        ownerId: widget.ownerId,
        groupKey: widget.groupKey,
      );
      if (!mounted || request != _loadRequest) return;
      final loaded = <String, String>{
        for (final e in saved)
          if ((e.value ?? '').isNotEmpty) e.paramName: e.value!,
      };
      final version = _latestServerTimestamp(saved);
      if (silent && (_dirty || _conflictCtrl.hasConflict)) {
        _conflictCtrl.applySnapshot({
          for (final name in {..._initial.keys, ...loaded.keys, ..._values.keys})
            name: loaded[name],
        }, version: version);
        _initial = Map.of(loaded);
      } else {
        _values
          ..clear()
          ..addAll(loaded);
        _initial = Map.of(loaded);
        _conflictCtrl.resetDirty(newBaseVersion: version);
      }
    } catch (e) {
      if (!mounted || request != _loadRequest || silent) return;
      _error = ErrorMessageMapper.map(e);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_saving || !_dirty || _conflictCtrl.hasWarning ||
        !ref.read(writeAccessProvider) ||
        !ref.read(permissionStateProvider).hasPermission(PermissionKey.savedLocationUpdate)) {
      return;
    }
    ++_loadRequest;
    setState(() => _saving = true);
    try {
      final result = await ref.read(gisDetailsServiceProvider).saveParams(
            groupKey: widget.groupKey,
            ownerType: widget.ownerType,
            ownerId: widget.ownerId,
            params: _values.entries
                .map((e) => GisParamValue(paramName: e.key, value: e.value))
                .toList(),
            ifUnmodifiedSince: _conflictCtrl.baseVersion,
          );
      if (!mounted) return;
      final applied = <String, String>{
        for (final e in result.params)
          if ((e.value ?? '').isNotEmpty) e.paramName: e.value!,
      };
      setState(() {
        _values
          ..clear()
          ..addAll(applied);
        _initial = Map.of(applied);
        _saving = false;
      });
      _conflictCtrl.resetDirty(
        newBaseVersion: result.updatedAt ?? _latestServerTimestamp(result.params),
      );
      _showSaved(result.warnings, queued: result.queued);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (!_conflictCtrl.handleHttpConflict(e)) {
        _showError(ErrorMessageMapper.map(e));
      }
    } finally {
      if (mounted && _refreshPending) {
        _refreshPending = false;
        _load(silent: true);
      }
    }
  }

  void _showSaved(List<String> warnings, {required bool queued}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (warnings.isEmpty) {
      messenger.showSnackBar(SnackBar(
        content: Text(queued ? 'Сведения сохранены на устройстве и ожидают отправки' : 'Сведения сохранены'),
        backgroundColor: AppTheme.green(context),
        duration: const Duration(seconds: 2),
      ));
      return;
    }
    messenger.showSnackBar(SnackBar(
      backgroundColor: AppTheme.orange(context),
      duration: const Duration(seconds: 8),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Сохранено, но ${warnings.length} '
              '${_plural(warnings.length, "значение", "значения", "значений")} '
              'портал может отклонить:'),
          const SizedBox(height: 4),
          ...warnings
              .take(3)
              .map((w) => Text('• $w', style: const TextStyle(fontSize: 12))),
          if (warnings.length > 3)
            Text('…и ещё ${warnings.length - 3}',
                style: const TextStyle(fontSize: 12)),
        ],
      ),
    ));
  }

  String _plural(int n, String one, String few, String many) {
    final mod100 = n % 100;
    if (mod100 >= 11 && mod100 <= 14) return many;
    switch (n % 10) {
      case 1:
        return one;
      case 2:
      case 3:
      case 4:
        return few;
      default:
        return many;
    }
  }

  void _showError(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: AppTheme.red(context),
      duration: const Duration(seconds: 6),
    ));
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Выйти без сохранения?'),
        content: const Text('Внесённые изменения не сохранены.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Остаться')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Выйти', style: TextStyle(color: AppTheme.red(ctx))),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx, false);
              _save();
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    return leave == true;
  }

  Color _secondaryTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFC7C7CC) : const Color(0xFF484850);
  }

  Color _placeholderTextColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFFB4B4BC) : const Color(0xFF52525B);
  }

  Color _readableAccent(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFF5AC8FA) : const Color(0xFF005EC4);
  }

  Color _inkColor(BuildContext context, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Color.alphaBlend(
      isDark ? Colors.white.withAlpha(64) : Colors.black.withAlpha(112),
      color.withAlpha(255),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final secondaryColor = _secondaryTextColor(context);
    final screenSize = MediaQuery.sizeOf(context);
    final screenW = screenSize.width;
    final isShortWindow = screenSize.height < 460;
    final dockSaveButton = isShortWindow || screenW < 600;
    final hPad = screenW < 360 ? 12.0 : 16.0;
    final writable = ref.watch(permissionStateProvider).hasPermission(PermissionKey.savedLocationUpdate) &&
        ref.watch(writeAccessProvider);
    final catalog = ref.watch(gisCatalogProvider);
    final showSaveButton = catalog.maybeWhen(
      data: (_) => writable && !_loading && _error == null,
      orElse: () => false,
    );

    Widget buildSaveFab({required bool docked, required bool compact}) {
      final fab = FloatingActionButton.extended(
        onPressed: _saving || !_dirty ? null : _save,
        elevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        disabledElevation: 0,
        focusElevation: 2,
        focusColor: Colors.white.withAlpha(64),
        extendedPadding: docked
            ? const EdgeInsets.symmetric(horizontal: 16)
            : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(docked ? 14 : 18),
          side: _dirty
              ? BorderSide.none
              : BorderSide(
                  color: cs.outlineVariant.withAlpha(isDark ? 120 : 170),
                  width: 1,
                ),
        ),
        backgroundColor: _dirty
            ? AppTheme.accent(context)
            : (isDark ? const Color(0xFF2C3440) : const Color(0xFFE4EAF2)),
        foregroundColor: _dirty ? Colors.white : secondaryColor,
        icon: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.check_rounded, size: 20),
        label: Text(
          _saving ? 'Сохранение…' : (_dirty ? 'Сохранить' : 'Сохранено'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
      if (!docked) return fab;
      return Theme(
        data: theme.copyWith(
          floatingActionButtonTheme: theme.floatingActionButtonTheme.copyWith(
            extendedSizeConstraints: BoxConstraints(
              minHeight: compact ? 38 : 44,
            ),
          ),
        ),
        child: fab,
      );
    }

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmLeave()) navigator.pop(true);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              catalog.maybeWhen(
                data: (groups) {
                  final group = groups
                      .where((g) => g.key == widget.groupKey)
                      .firstOrNull;
                  return Text(
                    group?.title ?? 'Сведения ГИС',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  );
                },
                orElse: () => const Text('Сведения ГИС'),
              ),
              Text(
                widget.ownerTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.25,
                  color: secondaryColor,
                ),
              ),
            ],
          ),
        ),
        body: SizedBox.expand(
          child: IosAdaptiveBody(
            maxWidth: 780,
            child: catalog.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => _buildError(ErrorMessageMapper.map(e)),
              data: (groups) {
                final group =
                    groups.where((g) => g.key == widget.groupKey).firstOrNull;
                if (group == null) {
                  return _buildError(
                      'Группа «${widget.groupKey}» отсутствует в шаблоне на сервере');
                }
                if (_loading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (_error != null) return _buildError(_error!);
                return _buildForm(
                  group,
                  compact: isShortWindow,
                  dockedSave: dockSaveButton,
                );
              },
            ),
          ),
        ),
        floatingActionButton: showSaveButton && !dockSaveButton
            ? buildSaveFab(docked: false, compact: false)
            : null,
        bottomNavigationBar: showSaveButton && dockSaveButton
            ? DecoratedBox(
                key: const ValueKey('gis_params_docked_save_bar'),
                decoration: BoxDecoration(
                  color: cs.surface.withAlpha(isDark ? 245 : 242),
                  border: Border(
                    top: BorderSide(color: AppTheme.glassBorder(context)),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  minimum: EdgeInsets.fromLTRB(
                    hPad,
                    isShortWindow ? 4 : 8,
                    hPad,
                    isShortWindow ? 4 : 8,
                  ),
                  child: Align(
                    alignment: Alignment.centerRight,
                    heightFactor: 1,
                    child: buildSaveFab(docked: true, compact: isShortWindow),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildError(String message) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IosEmptyState(
              icon: Icons.error_outline_rounded,
              iconColor: AppTheme.orange(context),
              title: 'Ошибка загрузки',
              subtitle: message,
              subtitleColor: _secondaryTextColor(context),
              action: FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Повторить'),
              ),
            ),
          ),
        ),
      );

  String _sectionOf(GisParamDef param) {
    final name = param.name;
    final cut = name.indexOf('.');
    if (cut <= 0) return 'Прочее';
    var head = name.substring(0, cut).trim();
    for (final prefix in const [
      'Внутридомовая инженерная система ',
      'Внутридомовая система ',
    ]) {
      if (head.startsWith(prefix)) {
        head = head.substring(prefix.length).trim();
        break;
      }
    }
    if (head.isEmpty) return 'Прочее';
    return head[0].toUpperCase() + head.substring(1);
  }

  Widget _buildForm(
    GisParamGroup group, {
    required bool compact,
    required bool dockedSave,
  }) {
    final query = _search.trim().toLowerCase();
    var params = group.params;
    if (query.isNotEmpty) {
      params =
          params.where((p) => p.name.toLowerCase().contains(query)).toList();
    }
    if (_onlyFilled) {
      params = params
          .where((p) => (_values[p.name] ?? '').isNotEmpty)
          .toList();
    }

    final filled = group.params
        .where((p) => (_values[p.name] ?? '').isNotEmpty)
        .length;

    final sections = <String, List<GisParamDef>>{};
    for (final param in params) {
      sections.putIfAbsent(_sectionOf(param), () => []).add(param);
    }

    final hPad = MediaQuery.sizeOf(context).width < 360 ? 12.0 : 16.0;
    final emptyState = IosEmptyState(
      icon: Icons.search_off_rounded,
      iconColor: AppTheme.accent(context),
      title: _onlyFilled ? 'Заполненных параметров нет' : 'Ничего не найдено',
      subtitle: _onlyFilled
          ? 'Снимите фильтр «Заполненные», чтобы увидеть все поля'
          : 'Попробуйте другой поисковый запрос',
      subtitleColor: _secondaryTextColor(context),
    );

    return ListView(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(
        hPad,
        compact ? 6 : 10,
        hPad,
        dockedSave ? (compact ? 10 : 16) : 96,
      ),
      children: [
        LiveConflictBanner(
          controller: _conflictCtrl,
          entityLabel: 'Параметры ГИС',
        ),
        _buildToolbar(group, filled, compact: compact),
        if (params.isEmpty)
          emptyState
        else
          for (final entry in sections.entries)
            _buildSection(
              group,
              entry.key,
              entry.value,
              forceOpen: query.isNotEmpty || _onlyFilled,
              compact: compact,
            ),
      ],
    );
  }

  Widget _buildToolbar(
    GisParamGroup group,
    int filled, {
    required bool compact,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final green = AppTheme.green(context);
    final accent = AppTheme.accent(context);
    final readableAccent = _readableAccent(context);
    final placeholderColor = _placeholderTextColor(context);
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final total = group.params.length;
    final progress = total == 0 ? 0.0 : filled / total;
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 6 : 10),
      child: Column(
        children: [
          IosGlassCard(
            padding: compact
                ? const EdgeInsets.fromLTRB(12, 8, 12, 10)
                : const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: compact ? 6 : 8,
                  children: [
                    Text(
                      'Заполнено $filled из $total',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        color: cs.onSurface,
                      ),
                    ),
                    FilterChip(
                      label: Text(
                        'Заполненные',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: _onlyFilled ? readableAccent : cs.onSurface,
                        ),
                      ),
                      selected: _onlyFilled,
                      checkmarkColor: readableAccent,
                      side: BorderSide(
                        color: _onlyFilled
                            ? accent.withAlpha(isDark ? 180 : 150)
                            : cs.outlineVariant.withAlpha(isDark ? 120 : 180),
                        width: 0.9,
                      ),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onSelected: (v) => setState(() => _onlyFilled = v),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 6 : 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 5,
                    backgroundColor: cs.onSurface.withAlpha(isDark ? 36 : 28),
                    color: filled == total && total > 0 ? green : null,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: compact ? 6 : 10),
          IosSearchBar(
            controller: _searchCtrl,
            hintText: 'Поиск параметра...',
            hintColor: placeholderColor,
            height: compact ? 40 : (textScale >= 1.35 ? 50 : 44),
            onChanged: (v) => setState(() => _search = v),
            onClear: () => setState(() => _search = ''),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(
    GisParamGroup group,
    String title,
    List<GisParamDef> params, {
    bool forceOpen = false,
    bool compact = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final secondaryColor = _secondaryTextColor(context);
    final filled =
        params.where((p) => (_values[p.name] ?? '').isNotEmpty).length;
    final open = forceOpen || _expanded.contains(title);

    return IosGlassCard(
      margin: EdgeInsets.only(bottom: compact ? 8 : 10),
      child: Column(
        children: [
          InkWell(
            onTap: forceOpen
                ? null
                : () => setState(() {
                      if (!_expanded.remove(title)) _expanded.add(title);
                    }),
            child: Padding(
              padding: compact
                  ? const EdgeInsets.fromLTRB(14, 10, 12, 10)
                  : const EdgeInsets.fromLTRB(14, 13, 12, 13),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  _countBadge(filled, params.length),
                  if (!forceOpen)
                    Icon(
                      open
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 22,
                      color: secondaryColor,
                    ),
                ],
              ),
            ),
          ),
          if (open) ...[
            const Divider(height: 1),
            const SizedBox(height: 4),
            for (final param in params) _buildParamField(group, param),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _countBadge(int filled, int total) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final secondaryColor = _secondaryTextColor(context);
    final complete = filled == total && total > 0;
    if (filled == 0) {
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
          decoration: BoxDecoration(
            color: AppTheme.subtleFill(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: cs.outlineVariant.withAlpha(isDark ? 110 : 150),
              width: 0.75,
            ),
          ),
          child: Text(
            '$filled/$total',
            style: TextStyle(
              color: secondaryColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }
    final accentColor = complete ? AppTheme.green(context) : AppTheme.accent(context);
    final ink = _inkColor(context, accentColor);
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
        decoration: BoxDecoration(
          color: accentColor.withAlpha(isDark ? 36 : 24),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: accentColor.withAlpha(isDark ? 105 : 85),
            width: 0.75,
          ),
        ),
        child: Text(
          '$filled/$total',
          style: TextStyle(
            color: ink,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  String _fieldLabel(GisParamDef param) {
    final label = param.label;
    final cut = label.indexOf('.');
    if (cut <= 0) return label;
    final tail = label.substring(cut + 1).trim();
    return tail.isEmpty ? label : tail;
  }

  void _setValue(String name, String? value) {
    setState(() {
      if (value == null || value.isEmpty) {
        _values.remove(name);
      } else {
        _values[name] = value;
      }
    });
  }

  static final _techParenRe = RegExp(
    r'^(?:год|дата|целое|количество|вещественное|строка|логическое|перечислимый|множественный)(?=$|[\s,;.)])',
    caseSensitive: false,
  );

  /// Извлекает человекочитаемое пояснение в скобках из названия параметра
  /// (например, «при наличии информации в технической документации»),
  /// отбрасывая технические пометки типа «(год, множественный)», «(целое)».
  String? _humanNoteFromName(GisParamDef param) {
    final notes = <String>[];
    for (final match in RegExp(r'\(([^()]+)\)').allMatches(param.name)) {
      final inner = match.group(1)?.trim() ?? '';
      if (inner.isEmpty || _techParenRe.hasMatch(inner)) continue;
      final capitalized =
          inner[0].toUpperCase() + (inner.length > 1 ? inner.substring(1) : '');
      if (!notes.contains(capitalized)) notes.add(capitalized);
    }
    return notes.isEmpty ? null : notes.join('. ');
  }

  List<int> _validYears(String? raw) {
    final result = <int>[];
    for (final part in splitMulti(raw)) {
      if (!RegExp(r'^\d{4}$').hasMatch(part)) continue;
      final y = int.tryParse(part);
      if (y != null && y >= gisYearMin && y <= gisYearMax) {
        result.add(y);
      }
    }
    return result;
  }

  bool _isBuildYearParam(GisParamDef p) =>
      p.code == '11527' ||
      (p.valueType == 'year' &&
          p.name.toLowerCase().startsWith('год постройки'));

  bool _isReconstructionYearParam(GisParamDef p) =>
      p.code == '13027' ||
      (p.valueType == 'year' && p.name.toLowerCase().contains('реконструкц'));

  bool _isCommissionYearParam(GisParamDef p) =>
      p.code == '20164' ||
      (p.valueType == 'year' &&
          p.name.toLowerCase().startsWith('год ввода в эксплуатацию'));

  bool _isCapitalRepairYearParam(GisParamDef p) =>
      p.valueType == 'year' &&
      p.name.toLowerCase().contains('капитального ремонта');

  bool _isPrivatizationDateParam(GisParamDef p) =>
      p.code == '11019' ||
      (p.valueType == 'date' && p.name.toLowerCase().contains('приватизац'));

  static const _networkPresenceCodes = <String, String>{
    '11789': 'sewage',
    '11801': 'gas',
    '11745': 'hot_water',
    '11767': 'cold_water',
    '11665': 'electric',
    '11707': 'heating',
  };

  String? _networkSystemStem(GisParamDef param) {
    final byCode = _networkPresenceCodes[param.code];
    if (byCode != null) return byCode;
    final low = param.name.toLowerCase();
    if (low.contains('водоотведен')) return 'sewage';
    if (low.contains('газоснабжен')) return 'gas';
    if (low.contains('горяч') && low.contains('водоснабжен')) {
      return 'hot_water';
    }
    if (low.contains('холодн') && low.contains('водоснабжен')) {
      return 'cold_water';
    }
    if (low.contains('электроснабжен')) return 'electric';
    if (low.contains('отоплен') || low.contains('отопительн')) {
      return 'heating';
    }
    return null;
  }

  bool _isNetworkPresenceParam(GisParamDef param) =>
      _networkPresenceCodes.containsKey(param.code) ||
      (param.valueType == 'bool' &&
          param.name.toLowerCase().startsWith('наличие '));

  bool _isNegativeChoice(String? raw) {
    final parts = splitMulti(raw);
    if (parts.isEmpty) return true;
    return parts.every((p) {
      final low = p.trim().toLowerCase();
      return low == 'нет' || low.startsWith('отсутствие');
    });
  }

  /// Неблокирующие подсказки при противоречиях введённых значений.
  ///
  /// В «Описании полей шаблона импорта сведений о МКД-16.8.0.0» нет правил
  /// портала, проверяющих логику износа > 100%, сочетание «Нет» с другими
  /// значениями, отсутствие сети при заполненных параметрах или порядок лет
  /// внутри одного листа, поэтому все проверки неблокирующие и формулируются
  /// как «стоит перепроверить данные», не выдавая за требование портала.
  String? _crossFieldNoticeFor(GisParamGroup group, GisParamDef param) {
    final notices = <String>[];
    final rawValue = _values[param.name];

    // 1. Проценты износа > 100%
    if (param.valueType == 'number' && param.unit?.trim() == '%') {
      for (final part in splitMulti(rawValue)) {
        final parsed = parseGisDecimal(part);
        if (parsed != null && parsed > 100) {
          notices.add(
            'Указано значение больше 100% ($part%) — стоит перепроверить данные.',
          );
          break;
        }
      }
    }

    // 2. Множественный справочник: «Нет» выбрано вместе с другими вариантами
    // или взаимоисключающие «оборудован / не оборудован» (код 20056).
    if (param.values.isNotEmpty && param.multiple) {
      final selected = splitMulti(rawValue);
      if (selected.length > 1) {
        final hasNo = selected.any((s) => s.trim().toLowerCase() == 'нет');
        if (hasNo) {
          notices.add(
            'Выбрано «Нет» вместе с другими вариантами — стоит перепроверить данные.',
          );
        }
        if (param.code == '20056' ||
            param.name.toLowerCase().contains('наличие электрооборудования')) {
          bool hasPair(String keyword) {
            final eq = selected.any((s) {
              final l = s.toLowerCase();
              return l.contains(keyword) &&
                  l.startsWith('оборудован');
            });
            final noEq = selected.any((s) {
              final l = s.toLowerCase();
              return l.contains(keyword) &&
                  l.startsWith('не оборудован');
            });
            return eq && noEq;
          }

          if (hasPair('электроплит') ||
              hasPair('электроотопительн') ||
              hasPair('электронагревательн')) {
            notices.add(
              'Одновременно выбраны «оборудован» и «не оборудован» для одного вида оборудования — стоит перепроверить данные.',
            );
          }
        }
      }
    }

    // 3. Внутридомовые сети: «Наличие системы = Нет», но заполнены характеристики этой же системы.
    if (group.key == 'house_networks') {
      final stem = _networkSystemStem(param);
      if (stem != null) {
        if (_isNetworkPresenceParam(param)) {
          if ((rawValue ?? '').trim().toLowerCase() == 'нет') {
            final hasDetails = group.params.any((other) {
              if (other.name == param.name || _isNetworkPresenceParam(other)) {
                return false;
              }
              if (_networkSystemStem(other) != stem) return false;
              return !_isNegativeChoice(_values[other.name]);
            });
            if (hasDetails) {
              notices.add(
                'Указано отсутствие системы, но заполнены её характеристики — стоит перепроверить данные.',
              );
            }
          }
        } else if (!_isNegativeChoice(rawValue)) {
          final presenceParam = group.params
              .where((p) =>
                  _isNetworkPresenceParam(p) && _networkSystemStem(p) == stem)
              .firstOrNull;
          if (presenceParam != null &&
              (_values[presenceParam.name] ?? '').trim().toLowerCase() ==
                  'нет') {
            notices.add(
              'Для этой системы указано «Наличие: Нет», но заполнена характеристика — стоит перепроверить данные.',
            );
          }
        }
      }
    }

    // 4. Хронологические проверки для годов и дат
    if (param.valueType == 'year' || param.valueType == 'date') {
      final currentYear = DateTime.now().year;
      final buildParam = group.params.where(_isBuildYearParam).firstOrNull;
      final reconParam =
          group.params.where(_isReconstructionYearParam).firstOrNull;
      final privParam =
          group.params.where(_isPrivatizationDateParam).firstOrNull;
      final commissionParam =
          group.params.where(_isCommissionYearParam).firstOrNull;

      final buildYears = buildParam == null
          ? const <int>[]
          : _validYears(_values[buildParam.name]);
      final reconYears = reconParam == null
          ? const <int>[]
          : _validYears(_values[reconParam.name]);
      final minBuild = buildYears.isEmpty ? null : buildYears.reduce(math.min);
      final minRecon = reconYears.isEmpty ? null : reconYears.reduce(math.min);
      final privYear = privParam == null
          ? null
          : parseGisDate(_values[privParam.name])?.year;

      if (_isReconstructionYearParam(param)) {
        if (minBuild != null) {
          final earlier = reconYears.where((y) => y < minBuild).toList();
          if (earlier.isNotEmpty) {
            notices.add(
              'Год реконструкции (${earlier.reduce(math.min)}) раньше года '
              'постройки ($minBuild) — стоит перепроверить данные.',
            );
          }
        }
        final future = reconYears.where((y) => y > currentYear).toList();
        if (future.isNotEmpty) {
          notices.add(
            'Указан год позже текущего (${future.reduce(math.max)}) — стоит перепроверить данные.',
          );
        }
      } else if (_isBuildYearParam(param)) {
        if (minBuild != null && minRecon != null && minRecon < minBuild) {
          notices.add(
            'Год постройки ($minBuild) позже года реконструкции ($minRecon) — стоит перепроверить данные.',
          );
        }
        if (minBuild != null && privYear != null && privYear < minBuild) {
          notices.add(
            'Год постройки ($minBuild) позже даты приватизации ($privYear) — стоит перепроверить данные.',
          );
        }
        final future = buildYears.where((y) => y > currentYear).toList();
        if (future.isNotEmpty) {
          notices.add(
            'Указан год позже текущего (${future.reduce(math.max)}) — стоит перепроверить данные.',
          );
        }
      } else if (param.valueType == 'date') {
        final dateYear = parseGisDate(rawValue)?.year;
        if (dateYear != null) {
          if (minBuild != null && dateYear < minBuild) {
            final kindLabel = _isPrivatizationDateParam(param)
                ? 'Год приватизации'
                : 'Год указанной даты';
            notices.add(
              '$kindLabel ($dateYear) раньше года постройки ($minBuild) — стоит перепроверить данные.',
            );
          }
          if (dateYear > currentYear) {
            notices.add(
              'Указана дата позже текущего года ($dateYear) — стоит перепроверить данные.',
            );
          }
        }
      } else if (_isCapitalRepairYearParam(param)) {
        final repairYears = _validYears(rawValue);
        final commissionYears = commissionParam == null
            ? const <int>[]
            : _validYears(_values[commissionParam.name]);
        final refMin = commissionYears.isNotEmpty
            ? commissionYears.reduce(math.min)
            : minBuild;
        if (refMin != null) {
          final earlier = repairYears.where((y) => y < refMin).toList();
          if (earlier.isNotEmpty) {
            final refLabel = commissionYears.isNotEmpty
                ? 'года ввода в эксплуатацию'
                : 'года постройки';
            notices.add(
              'Год капитального ремонта (${earlier.reduce(math.min)}) раньше '
              '$refLabel ($refMin) — стоит перепроверить данные.',
            );
          }
        }
        final future = repairYears.where((y) => y > currentYear).toList();
        if (future.isNotEmpty) {
          notices.add(
            'Указан год позже текущего (${future.reduce(math.max)}) — стоит перепроверить данные.',
          );
        }
      } else if (param.valueType == 'year') {
        final years = _validYears(rawValue);
        final future = years.where((y) => y > currentYear).toList();
        if (future.isNotEmpty) {
          notices.add(
            'Указан год позже текущего (${future.reduce(math.max)}) — стоит перепроверить данные.',
          );
        }
      }
    }

    return notices.isEmpty ? null : notices.join('\n');
  }

  Widget _buildParamField(GisParamGroup group, GisParamDef param) {
    final value = _values[param.name];
    if (!ref
            .watch(permissionStateProvider)
            .hasPermission(PermissionKey.savedLocationUpdate) ||
        !ref.watch(writeAccessProvider)) {
      final secondaryColor = _secondaryTextColor(context);
      return ListTile(
        title: Text(_fieldLabel(param)),
        subtitle: Text(
          value == null || value.isEmpty ? 'Не заполнено' : value,
          style: TextStyle(
            color: value == null || value.isEmpty
                ? secondaryColor
                : Theme.of(context).colorScheme.onSurface,
          ),
        ),
      );
    }

    final notice = _crossFieldNoticeFor(group, param);

    if (param.values.isNotEmpty) {
      return SelectWithCustomInput(
        allowCustom: false,
        prominentStyle: true,
        label: _fieldLabel(param),
        value: value,
        values: param.values,
        multiple: param.multiple,
        emptyLabel: param.multiple
            ? 'Выбрать один или несколько вариантов'
            : 'Выбрать из справочника',
        helperText: _hintFor(param),
        notice: notice,
        unit: param.unit,
        onChanged: (v) => _setValue(param.name, v),
      );
    }

    if (param.valueType == 'bool') {
      return SelectWithCustomInput(
        allowCustom: false,
        prominentStyle: true,
        label: _fieldLabel(param),
        value: value,
        values: const ['Да', 'Нет'],
        emptyLabel: 'Не заполнено',
        helperText: _hintFor(param),
        notice: notice,
        onChanged: (v) => _setValue(param.name, v),
      );
    }

    return GisValueField(
      label: _fieldLabel(param),
      value: value,
      valueType: param.valueType,
      unit: param.unit,
      multiple: param.multiple,
      useYearPicker: param.valueType == 'year',
      hint: _hintFor(param),
      notice: notice,
      onChanged: (v) => _setValue(param.name, v),
    );
  }

  String? _hintFor(GisParamDef param) {
    final parts = <String>[];
    final note = _humanNoteFromName(param);
    if (note != null) parts.add(note);

    if (param.values.isNotEmpty) {
      final count = param.values.length;
      final countWord = _plural(count, 'вариант', 'варианта', 'вариантов');
      parts.add(
        param.multiple
            ? 'Можно выбрать несколько вариантов из справочника ($count $countWord) — в шаблон ГИС ЖКХ уйдут отдельными строками без повторов.'
            : 'Выбор из справочника каталога ($count $countWord).',
      );
    } else {
      switch (param.valueType) {
        case 'year':
          parts.add(
            param.multiple
                ? 'Выбор года в календаре (1600–2215). Можно выбрать несколько лет — в шаблон ГИС ЖКХ уйдут отдельными строками без повторов.'
                : 'Выбор года в календаре (1600–2215)',
          );
          break;
        case 'date':
          parts.add('Дата в формате ДД.ММ.ГГГГ');
          break;
        case 'integer':
          parts.add('Целое число, до 9 цифр');
          break;
        case 'number':
          if (param.unit?.trim() == '%') {
            parts.add('Проценты от 0 до 100, разделитель — точка или запятая');
          } else {
            parts.add(
              param.multiple
                  ? 'Число (разделитель — точка или запятая). Можно добавить несколько значений — в файл уйдут отдельными строками.'
                  : 'Число, разделитель — точка или запятая',
            );
          }
          break;
        case 'enum':
          parts.add('Список значений справочника отсутствует в каталоге.');
          break;
        default:
          if (param.multiple) {
            parts.add(
              'Можно добавить несколько значений — в шаблон ГИС ЖКХ уйдут отдельными строками без повторов.',
            );
          }
          break;
      }
    }
    return parts.isEmpty ? null : parts.join('\n');
  }
}
